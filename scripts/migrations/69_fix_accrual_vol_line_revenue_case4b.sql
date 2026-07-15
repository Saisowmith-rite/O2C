--==============================================================
-- migrations/69_fix_accrual_vol_line_revenue_case4b.sql
--
-- FIX: oc_rc_vol_line_revenue (used by the Accrual Volume tab / actual
--   billing, migration 58) was calling pkg_oc_calc.compute_fixed_flat_db
--   (Case 4b: Fixed Amount + Flat deadband) two ways wrong:
--
--   1. Missing the p_rate argument entirely, so it always used migration
--      68's backward-compatible fallback (raw ARC/RRC Unit Rate, not
--      netted against Rate) even after 68 is deployed.
--
--   2. Missing the revenue_calc_from argument entirely -- every argument
--      after it silently shifted one position, so p_mbg_applicable
--      received the MBG *amount* (a number) instead of 'Yes'/'No'.
--      Since apply_mbg checks `p_mbg_applicable = 'Yes'`, this evaluated
--      false always: MBG has never floored Case 4b's revenue correctly
--      in this Accrual/actual-billing path.
--
-- FIX: added `p_rate => v_rc_line.rate` and put
--   `NVL(v_rc_line.revenue_calc_from, 'Deadband')` back in its correct
--   argument position, matching the corrected call already used
--   elsewhere in pkg_oc_calc.compute_line and pkg_oc_estimation.
--
-- PREREQUISITE: run migration 68 first (this function calls
--   pkg_oc_calc.compute_fixed_flat_db with the new p_rate parameter --
--   if 68 hasn't been deployed yet, this migration will still compile
--   (p_rate is a named-parameter call against whatever signature is
--   live), but the netting fix only takes effect once 68 is also live).
--
-- SCOPE: this is a standalone FUNCTION, not a package, so it is safe to
--   redeploy on its own without the divergence risk that blocked
--   updating pkg_oc_estimation.compute_vol_rev in the same way (see
--   prod_db_scripts memory item 18) -- pkg_oc_estimation still needs a
--   separate, manual, carefully-reconciled patch; not covered here.
--
-- Safe to re-run. Run this against SIT/UAT/prod (after migration 68).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT 69 — Recompile oc_rc_vol_line_revenue: add p_rate + fix
PROMPT      revenue_calc_from argument shift for Case 4b (Accrual path)
PROMPT ============================================================

CREATE OR REPLACE FUNCTION oc_rc_vol_line_revenue(
  p_rc_line_id IN NUMBER,
  p_volume     IN NUMBER
) RETURN NUMBER IS
  v_rc_line oc_rc_vol_line%ROWTYPE;
  v_slabs   pkg_oc_calc.t_slab_tab;
  v_tiers   pkg_oc_calc.t_tier_tab;
  v_res     pkg_oc_calc.t_result;
  v_i       PLS_INTEGER := 0;
BEGIN
  IF p_rc_line_id IS NULL OR p_volume IS NULL THEN RETURN NULL; END IF;
  SELECT * INTO v_rc_line FROM oc_rc_vol_line WHERE line_id = p_rc_line_id;

  IF v_rc_line.rate_type = 'Flat' THEN
    IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
      v_res := pkg_oc_calc.compute_flat(p_volume, v_rc_line.rate,
                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
    ELSIF v_rc_line.deadband_type = 'Flat' THEN
      v_res := pkg_oc_calc.compute_flat_flat_db(
                 p_volume, v_rc_line.rate, v_rc_line.baseline_volume,
                 v_rc_line.upside_pct, v_rc_line.downside_pct,
                 v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
                 NVL(v_rc_line.revenue_calc_from, 'Entered Volume'),
                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
    ELSE
      FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                       unit_rate_change_pct, tier_unit_rate, tier_amount
                  FROM oc_rc_vol_tier WHERE line_id = v_rc_line.line_id
                 ORDER BY direction, tier_no) LOOP
        v_i := v_i + 1;
        v_tiers(v_i).direction            := t.direction;
        v_tiers(v_i).tier_no              := t.tier_no;
        v_tiers(v_i).tier_label           := t.tier_label;
        v_tiers(v_i).volume_from          := t.volume_from;
        v_tiers(v_i).volume_to            := t.volume_to;
        v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
        v_tiers(v_i).tier_unit_rate       := t.tier_unit_rate;
        v_tiers(v_i).tier_amount          := t.tier_amount;
      END LOOP;
      v_res := pkg_oc_calc.compute_flat_tier_db(
                 p_volume, v_rc_line.rate, v_rc_line.baseline_volume,
                 v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
                 CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
                 NVL(v_rc_line.revenue_calc_from, 'Deadband'),
                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
    END IF;

  ELSIF v_rc_line.rate_type = 'Slab Incremental' THEN
    FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
      v_i := v_i + 1;
      v_slabs(v_i).slab_no     := s.slab_no;
      v_slabs(v_i).volume_from := s.volume_from;
      v_slabs(v_i).volume_to   := s.volume_to;
      v_slabs(v_i).slab_rate   := s.slab_rate;
    END LOOP;
    v_res := pkg_oc_calc.compute_slab_incr(p_volume, v_slabs,
               v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

  ELSIF v_rc_line.rate_type = 'Slab Bulk' THEN
    FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
      v_i := v_i + 1;
      v_slabs(v_i).slab_no     := s.slab_no;
      v_slabs(v_i).volume_from := s.volume_from;
      v_slabs(v_i).volume_to   := s.volume_to;
      v_slabs(v_i).slab_rate   := s.slab_rate;
    END LOOP;
    v_res := pkg_oc_calc.compute_slab_bulk(p_volume, v_slabs,
               v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

  ELSIF v_rc_line.rate_type = 'Fixed Amount' THEN
    IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
      v_res := pkg_oc_calc.compute_fixed_no_db(p_volume, v_rc_line.fixed_amount,
                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
    ELSIF v_rc_line.deadband_type = 'Flat' THEN
      v_res := pkg_oc_calc.compute_fixed_flat_db(
                 p_volume, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
                 v_rc_line.upside_pct, v_rc_line.downside_pct,
                 v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
                 NVL(v_rc_line.revenue_calc_from, 'Deadband'),
                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount,
                 p_rate => v_rc_line.rate);
    ELSE
      FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                       unit_rate_change_pct, tier_unit_rate, tier_amount
                  FROM oc_rc_vol_tier WHERE line_id = v_rc_line.line_id
                 ORDER BY direction, tier_no) LOOP
        v_i := v_i + 1;
        v_tiers(v_i).direction            := t.direction;
        v_tiers(v_i).tier_no              := t.tier_no;
        v_tiers(v_i).tier_label           := t.tier_label;
        v_tiers(v_i).volume_from          := t.volume_from;
        v_tiers(v_i).volume_to            := t.volume_to;
        v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
        v_tiers(v_i).tier_unit_rate       := t.tier_unit_rate;
        v_tiers(v_i).tier_amount          := t.tier_amount;
      END LOOP;
      v_res := pkg_oc_calc.compute_fixed_tier_db(
                 p_volume, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
                 v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
                 CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
                 NVL(v_rc_line.revenue_calc_from, 'Deadband'),
                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
    END IF;
  END IF;

  RETURN NVL(v_res.final_billing_amount, 0);
EXCEPTION
  WHEN NO_DATA_FOUND THEN RETURN NULL;
END oc_rc_vol_line_revenue;
/
SHOW ERRORS

PROMPT
PROMPT ============================================================
PROMPT  69_fix_accrual_vol_line_revenue_case4b.sql complete.
PROMPT ============================================================
