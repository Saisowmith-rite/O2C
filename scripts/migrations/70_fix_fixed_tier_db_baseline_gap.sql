--==============================================================
-- migrations/70_fix_fixed_tier_db_baseline_gap.sql
--
-- FIX: Case 4a2 (Volume, Rate Type = Fixed Amount, Deadband Type = Tier
--      Based / Tier Range Based, Revenue Calc From = Baseline Volume) was
--      not billing/crediting the gap zone between Baseline Volume and the
--      deadband boundary at all -- migration 65 fixed the %-derived tier
--      band math for the Deadband basis, but deliberately left Baseline
--      Volume basis unhandled for this function (see that migration's
--      comment), since Fixed Amount has no per-unit Rate to bill that gap
--      at like Flat Rate type does (compute_flat_tier_db, migration 64).
--
-- ROOT CAUSE: the %-derived tier band loop always anchored Tier 1 right
--   after the deadband boundary (v_up/v_lo), regardless of Revenue Calc
--   From. So on Baseline Volume basis, units between Baseline and the
--   boundary were never covered by any tier and billed at zero.
--
-- FIX (superseded once already within this same migration file -- see
--   below; this is the corrected version, never having gone past dev):
--   an earlier version of this fix re-anchored bands by dividing each
--   tier's % Change by Upside/Downside % (v_n = ROUND(pct/up_pct)). That
--   broke the moment two tiers share the same % Change -- which is exactly
--   what happens in practice: Fixed Amount has no per-unit Rate, so to
--   bill the Baseline-to-boundary gap under Baseline Volume basis, the
--   user must manually add an extra leading tier to cover it, and that
--   tier's % Change commonly duplicates the next tier's (e.g. both "10%").
--   Both tiers then divided to the same band and their rates got summed
--   -- a real double-count caught via live testing (Vol=4600 came back as
--   61,000 instead of 44,000).
--
--   The corrected fix positions tiers by their ORDER (tier_no, ascending)
--   instead: the first tier in sequence gets the band closest to the
--   anchor (Baseline for Baseline Volume basis, the deadband boundary
--   otherwise), the second tier gets the next band, and so on -- %% Change
--   is no longer used for positioning at all, only for display/breakdown
--   text. This is a strict generalization: it reproduces identical results
--   for every already-correct case (order and %-derived position always
--   coincided there), and additionally handles the duplicate-%-Change gap
--   tier correctly. Confirmed against the Rate Card UI (main-rc-detail-
--   page-chains/addTierChain.js) that tier_no really is a plain, reliable,
--   sequential-per-direction counter -- there is no separate "Tier 0"
--   concept; the label is just free text the user typed.
--
-- Verified against Volume Billing Calculations.xlsx AND against the exact
-- (duplicate-%-Change) tier data from the live rate card that exposed the
-- bug in the first version of this fix:
--   Case 4a2 (Tier Based, Baseline basis):
--     Vol=4600 -> 44,000   Vol=4900 -> 57,000   Vol=6000 -> 97,000
--     Vol=3700 -> raw 250, MBG floors to 12,000 (MBG=Yes/12000 per the
--       shared Case 4a header; the spec sheet's own Remarks column for
--       this row says so even though its Total cell literally shows the
--       raw 250 -- same pattern as the already-accepted 4a1/Deadband
--       V=3700 row, which floors 10,250 -> 12,000 the same way)
--   Case 4c1/4c2 (Tier Range Based, both bases) -- previously had ZERO
--   self_test coverage; added here, all 12 scenarios verified exact match.
--
-- Deadband-basis behavior (migration 65) and every other function in this
-- package are unchanged.
--
-- Safe to re-run (CREATE OR REPLACE, idempotent) even if you already ran
-- an earlier copy of this file today -- this replaces it outright.
-- Run against SIT/UAT/prod, then:
--   SET SERVEROUTPUT ON;
--   EXEC pkg_oc_calc.self_test;
-- and confirm "SELF-TEST PASSED" with no FAIL lines.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT 70 — Recompile pkg_oc_calc: position compute_fixed_tier_db's
PROMPT      Baseline-basis tier ladder by tier_no order, not % Change
PROMPT ============================================================

CREATE OR REPLACE PACKAGE pkg_oc_calc AS

  TYPE t_slab IS RECORD (
    slab_no     NUMBER,
    volume_from NUMBER,
    volume_to   NUMBER,
    slab_rate   NUMBER
  );
  TYPE t_slab_tab IS TABLE OF t_slab INDEX BY PLS_INTEGER;

  TYPE t_tier IS RECORD (
    direction             VARCHAR2(3),
    tier_no               NUMBER,
    tier_label            VARCHAR2(50),
    volume_from           NUMBER,
    volume_to             NUMBER,
    unit_rate_change_pct  NUMBER,
    tier_unit_rate        NUMBER,
    tier_amount           NUMBER
  );
  TYPE t_tier_tab IS TABLE OF t_tier INDEX BY PLS_INTEGER;

  TYPE t_result IS RECORD (
    calculated_revenue    NUMBER,
    final_billing_amount  NUMBER,
    mbg_override_flag     VARCHAR2(1),
    zone_label            VARCHAR2(80),
    breakdown             VARCHAR2(4000)
  );

  FUNCTION compute_flat(
    p_volume NUMBER, p_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_slab_incr(
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_slab_bulk(
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_fixed_no_db(
    p_volume NUMBER, p_fixed NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  -- p_rate is appended (not inserted positionally) and defaults to NULL so
  -- that any caller not yet updated to pass it -- e.g. pkg_oc_estimation or
  -- oc_rc_vol_line_revenue, which live outside this pkg_oc_calc-only
  -- migration -- keeps compiling and running unchanged (falls back to the
  -- pre-fix, un-netted behavior) rather than erroring on wrong arg count.
  FUNCTION compute_fixed_flat_db(
    p_volume            NUMBER,
    p_fixed             NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_arc_rate          NUMBER,
    p_rrc_rate          NUMBER,
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL,
    p_rate              NUMBER   DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_fixed_tier_db(
    p_volume            NUMBER,
    p_fixed             NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_tiers             t_tier_tab,
    p_range_based       VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_flat_flat_db(
    p_volume              NUMBER,
    p_rate                NUMBER,
    p_baseline            NUMBER,
    p_up_pct              NUMBER,
    p_dn_pct              NUMBER,
    p_arc_rate            NUMBER,
    p_rrc_rate            NUMBER,
    p_revenue_calc_from   VARCHAR2 DEFAULT 'Entered Volume',
    p_mbg_applicable      VARCHAR2 DEFAULT 'No',
    p_mbg                 NUMBER   DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_flat_tier_db(
    p_volume            NUMBER,
    p_rate              NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_tiers             t_tier_tab,
    p_range_based       VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result;

  PROCEDURE compute_line (p_calc_line_id IN NUMBER);
  PROCEDURE compute_calc (p_calc_id      IN NUMBER);
  PROCEDURE self_test;

END pkg_oc_calc;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_oc_calc AS

  PROCEDURE apply_mbg (
    p_calc_rev IN NUMBER, p_mbg_applicable IN VARCHAR2, p_mbg IN NUMBER,
    x_final OUT NUMBER, x_override OUT VARCHAR2
  ) IS
  BEGIN
    IF p_mbg_applicable = 'Yes' AND p_mbg IS NOT NULL AND p_calc_rev < p_mbg THEN
      x_final := p_mbg; x_override := 'Y';
    ELSE
      x_final := p_calc_rev; x_override := 'N';
    END IF;
  END apply_mbg;

  FUNCTION compute_flat(
    p_volume NUMBER, p_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS r t_result; BEGIN
    r.calculated_revenue := ROUND(p_volume * p_rate, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Flat';
    r.breakdown  := p_volume || ' x ' || p_rate || ' = ' || r.calculated_revenue;
    RETURN r;
  END compute_flat;

  FUNCTION compute_slab_incr(
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r t_result; v_running NUMBER := 0; v_units NUMBER; v_slab_rev NUMBER;
    v_eff_to NUMBER; v_bd VARCHAR2(4000); i PLS_INTEGER;
  BEGIN
    i := p_slabs.FIRST;
    WHILE i IS NOT NULL LOOP
      EXIT WHEN p_volume < p_slabs(i).volume_from;
      v_eff_to := NVL(p_slabs(i).volume_to, p_volume);
      v_units  := LEAST(p_volume, v_eff_to) - p_slabs(i).volume_from + 1;
      IF v_units > 0 THEN
        v_slab_rev := ROUND(v_units * p_slabs(i).slab_rate, 2);
        v_running  := v_running + v_slab_rev;
        v_bd := v_bd || 'Slab '||p_slabs(i).slab_no||': '||v_units||' x '||p_slabs(i).slab_rate||' = '||v_slab_rev||CHR(10);
      END IF;
      i := p_slabs.NEXT(i);
    END LOOP;
    r.calculated_revenue := v_running;
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Slab Incremental'; r.breakdown := v_bd || 'Total = ' || r.calculated_revenue;
    RETURN r;
  END compute_slab_incr;

  FUNCTION compute_slab_bulk(
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS r t_result; v_rate NUMBER; i PLS_INTEGER; BEGIN
    i := p_slabs.FIRST;
    WHILE i IS NOT NULL LOOP
      IF p_volume >= p_slabs(i).volume_from
         AND (p_slabs(i).volume_to IS NULL OR p_volume <= p_slabs(i).volume_to) THEN
        v_rate := p_slabs(i).slab_rate; EXIT;
      END IF;
      i := p_slabs.NEXT(i);
    END LOOP;
    r.calculated_revenue := ROUND(p_volume * v_rate, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Slab Bulk'; r.breakdown := p_volume || ' x ' || v_rate || ' = ' || r.calculated_revenue;
    RETURN r;
  END compute_slab_bulk;

  FUNCTION compute_fixed_no_db(
    p_volume NUMBER, p_fixed NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS r t_result; BEGIN
    r.calculated_revenue := ROUND(p_fixed, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Fixed'; r.breakdown := 'Fixed amount = ' || p_fixed;
    RETURN r;
  END compute_fixed_no_db;

  -- p_revenue_calc_from controls adjustment reference point:
  --   DBVol: ARC adj from vUp,      RRC adj from vLo
  --   BLVol: ARC adj from baseline, RRC adj from baseline
  --
  -- FIX: ARC/RRC Unit Rate are reductions off the plain Rate, not the
  -- excess/shortfall rate itself (spec: "rate will be 39 (50-11)"), same
  -- issue and same fix as compute_flat_flat_db. p_rate is appended (not
  -- inserted positionally) and defaults to NULL so any caller not yet
  -- updated to pass it -- pkg_oc_estimation, oc_rc_vol_line_revenue, both
  -- outside this pkg_oc_calc-only migration -- keeps compiling and running
  -- unchanged (falls back to the pre-fix, un-netted rate) instead of
  -- erroring on a signature mismatch.
  FUNCTION compute_fixed_flat_db(
    p_volume            NUMBER,
    p_fixed             NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_arc_rate          NUMBER,
    p_rrc_rate          NUMBER,
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL,
    p_rate              NUMBER   DEFAULT NULL
  ) RETURN t_result IS
    r         t_result;
    v_up      NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo      NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_ref_arc NUMBER;
    v_ref_rrc NUMBER;
    v_eff_arc NUMBER := CASE WHEN p_rate IS NULL THEN NVL(p_arc_rate,0) ELSE NVL(p_rate,0) - NVL(p_arc_rate,0) END;
    v_eff_rrc NUMBER := CASE WHEN p_rate IS NULL THEN NVL(p_rrc_rate,0) ELSE NVL(p_rate,0) - NVL(p_rrc_rate,0) END;
    v_adj     NUMBER := 0;
  BEGIN
    v_ref_arc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_up END;
    v_ref_rrc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_lo END;
    IF p_volume > v_up THEN
      v_adj        := ROUND((p_volume - v_ref_arc) * v_eff_arc, 2);
      r.zone_label := 'ARC';
      r.breakdown  := 'Fixed '||p_fixed||' + ARC('||(p_volume-v_ref_arc)||' x '||v_eff_arc||')='||v_adj;
    ELSIF p_volume < v_lo THEN
      v_adj        := -ROUND((v_ref_rrc - p_volume) * v_eff_rrc, 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Fixed '||p_fixed||' - RRC('||(v_ref_rrc-p_volume)||' x '||v_eff_rrc||')='||ABS(v_adj);
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := 'Within deadband ['||v_lo||', '||v_up||'] => fixed';
    END IF;
    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_fixed_flat_db;

  -- ARC Tier Based:   include if tier.from >= v_ref_arc AND vol >= tier.from
  --                   units = LEAST(vol, tier.to) - tier.from + 1
  -- RRC Tier Based:   units = LEAST(tier.to, v_ref_rrc) - GREATEST(vol, tier.from-1)
  -- Tier Range Based: match where vol falls in [tier.from, tier.to]
  -- FIX: ARC/RRC tiers arrive from the UI with only a % Change (Volume
  -- From/To are never captured). % Change is validated at save time to be a
  -- whole multiple of Upside %/Downside %, so tier N covers the Nth
  -- baseline-width band beyond the deadband boundary. Derive volume_from/
  -- volume_to from that before matching, instead of trusting the
  -- always-NULL stored values (which made every tier apply to the full
  -- excess/shortfall and get summed). Mirrors compute_flat_tier_db.
  --
  -- FIX (Case 4a, Baseline Volume basis): unlike compute_flat_tier_db, this
  -- function does NOT synthesize a separate Baseline-Volume gap tier --
  -- Fixed Amount has no per-unit Rate to bill that zone at. Instead, when
  -- Revenue Calc From = Baseline Volume, the entire %-derived tier ladder
  -- is re-anchored to start right after Baseline (instead of right after
  -- the deadband boundary), so Tier 1 itself absorbs the baseline-to-
  -- boundary gap at its own tier rate. Confirmed against the spec sheet's
  -- Case 4a2 (Baseline Volume) numbers.
  FUNCTION compute_fixed_tier_db(
    p_volume            NUMBER,
    p_fixed             NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_tiers             t_tier_tab,
    p_range_based       VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result IS
    r         t_result;
    v_up      NUMBER := p_baseline*(1+NVL(p_up_pct,0)/100);
    v_lo      NUMBER := p_baseline*(1-NVL(p_dn_pct,0)/100);
    v_ref_arc NUMBER;
    v_ref_rrc NUMBER;
    v_adj     NUMBER := 0;
    v_units   NUMBER;
    v_eff_to  NUMBER;
    v_tier_rev NUMBER;
    v_bd      VARCHAR2(4000);
    i         PLS_INTEGER;
    v_is_arc  BOOLEAN;
    v_tiers        t_tier_tab;
    v_arc_cnt      PLS_INTEGER := 0;
    v_rrc_cnt      PLS_INTEGER := 0;
    v_arc_k        PLS_INTEGER := 0;
    v_rrc_k        PLS_INTEGER := 0;
    v_width        NUMBER;
  BEGIN
    IF p_volume > v_up THEN
      v_is_arc := TRUE;  r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN
      v_is_arc := FALSE; r.zone_label := 'RRC';
    ELSE
      r.zone_label         := 'Within Band';
      r.calculated_revenue := ROUND(p_fixed, 2);
      apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
      r.breakdown := 'Within deadband ['||v_lo||', '||v_up||'] => fixed '||p_fixed;
      RETURN r;
    END IF;

    v_ref_arc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_up END;
    v_ref_rrc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_lo END;

    v_tiers := p_tiers;
    i := v_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_tiers(i).volume_from IS NULL AND v_tiers(i).unit_rate_change_pct IS NOT NULL THEN
        IF v_tiers(i).direction = 'ARC' THEN
          v_arc_cnt := v_arc_cnt + 1;
        ELSIF v_tiers(i).direction = 'RRC' THEN
          v_rrc_cnt := v_rrc_cnt + 1;
        END IF;
      END IF;
      i := v_tiers.NEXT(i);
    END LOOP;

    -- Position each tier by its ORDER (tier_no, ascending -- callers already
    -- supply v_tiers pre-sorted "ORDER BY direction, tier_no"), anchored at
    -- v_ref_arc/v_ref_rrc (baseline for Baseline Volume basis, the deadband
    -- boundary otherwise) -- NOT by dividing % Change by Upside/Downside %.
    -- % Change is free-text-adjacent documentation on the Rate Card screen,
    -- not a reliable positional key: when Revenue Calc From = Baseline
    -- Volume, Fixed Amount has no per-unit Rate to auto-bill the baseline-
    -- to-boundary gap at (unlike Flat Rate, see compute_flat_tier_db), so
    -- the user manually adds an extra leading tier to cover it -- and that
    -- tier's % Change commonly duplicates the next tier's (e.g. both "10%"),
    -- which broke the old division-based math (both mapped to the same
    -- band). Ordering by tier_no sidesteps that entirely.
    i := v_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_tiers(i).volume_from IS NULL AND v_tiers(i).unit_rate_change_pct IS NOT NULL THEN
        IF v_tiers(i).direction = 'ARC' AND NVL(p_up_pct,0) > 0 THEN
          v_width := p_baseline * p_up_pct / 100;
          v_arc_k := v_arc_k + 1;
          v_tiers(i).volume_from := v_ref_arc + (v_arc_k - 1) * v_width + 1;
          IF v_arc_k != v_arc_cnt THEN
            v_tiers(i).volume_to := v_ref_arc + v_arc_k * v_width;
          END IF;
        ELSIF v_tiers(i).direction = 'RRC' AND NVL(p_dn_pct,0) > 0 THEN
          v_width := p_baseline * p_dn_pct / 100;
          v_rrc_k := v_rrc_k + 1;
          v_tiers(i).volume_to := v_ref_rrc - (v_rrc_k - 1) * v_width;
          IF v_rrc_k = v_rrc_cnt THEN
            v_tiers(i).volume_from := 1;
          ELSE
            v_tiers(i).volume_from := v_ref_rrc - v_rrc_k * v_width + 1;
          END IF;
        END IF;
      END IF;
      i := v_tiers.NEXT(i);
    END LOOP;

    i := v_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND v_tiers(i).direction = 'ARC' THEN
        IF p_range_based = 'Y' THEN
          IF p_volume >= v_tiers(i).volume_from AND
             (v_tiers(i).volume_to IS NULL OR p_volume <= v_tiers(i).volume_to) THEN
            v_tier_rev := ROUND(v_tiers(i).tier_amount, 2);
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd||v_tiers(i).tier_label||': range match => +'||v_tier_rev||CHR(10);
          END IF;
        ELSE
          IF v_tiers(i).volume_from IS NULL THEN
            v_eff_to   := NVL(v_tiers(i).volume_to, p_volume);
            v_units    := LEAST(p_volume, v_eff_to) - v_ref_arc;
            IF v_units > 0 THEN
              v_tier_rev := ROUND(v_units * v_tiers(i).tier_unit_rate, 2);
              v_adj := v_adj + v_tier_rev;
              v_bd  := v_bd||v_tiers(i).tier_label||': '||v_units||' x '||v_tiers(i).tier_unit_rate||' = +'||v_tier_rev||CHR(10);
            END IF;
          ELSIF v_tiers(i).volume_from >= v_ref_arc AND p_volume >= v_tiers(i).volume_from THEN
            v_eff_to   := NVL(v_tiers(i).volume_to, p_volume);
            v_units    := LEAST(p_volume, v_eff_to) - v_tiers(i).volume_from + 1;
            IF v_units > 0 THEN
              v_tier_rev := ROUND(v_units * v_tiers(i).tier_unit_rate, 2);
              v_adj := v_adj + v_tier_rev;
              v_bd  := v_bd||v_tiers(i).tier_label||': '||v_units||' x '||v_tiers(i).tier_unit_rate||' = +'||v_tier_rev||CHR(10);
            END IF;
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND v_tiers(i).direction = 'RRC' THEN
        IF p_range_based = 'Y' THEN
          IF p_volume >= v_tiers(i).volume_from AND
             (v_tiers(i).volume_to IS NULL OR p_volume <= v_tiers(i).volume_to) THEN
            v_tier_rev := ROUND(v_tiers(i).tier_amount, 2);
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||v_tiers(i).tier_label||': range match => -'||v_tier_rev||CHR(10);
          END IF;
        ELSE
          IF v_tiers(i).volume_from IS NULL THEN
            v_units := v_ref_rrc - p_volume;
          ELSE
            v_units := LEAST(NVL(v_tiers(i).volume_to, v_ref_rrc), v_ref_rrc)
                       - GREATEST(p_volume, v_tiers(i).volume_from - 1);
          END IF;
          IF v_units > 0 THEN
            v_tier_rev := ROUND(v_units * v_tiers(i).tier_unit_rate, 2);
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||v_tiers(i).tier_label||': '||v_units||' x '||v_tiers(i).tier_unit_rate||' = -'||v_tier_rev||CHR(10);
          END IF;
        END IF;
      END IF;
      i := v_tiers.NEXT(i);
    END LOOP;

    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Fixed '||p_fixed||
                   ' (ref='||CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                                  THEN 'baseline' ELSE 'deadband' END||')'||CHR(10)||
                   v_bd||'Total = '||r.calculated_revenue;
    RETURN r;
  END compute_fixed_tier_db;

  -- Base is always baseline × rate when deadband is active.
  -- p_revenue_calc_from controls ARC/RRC reference point only, not base.
  --
  -- FIX: ARC/RRC Unit Rate are reductions off the plain Rate, not the
  -- excess/shortfall rate itself -- the spec sheet is explicit about this
  -- ("rate will be 39 (50-11)"). Effective ARC rate = Rate - ARC Unit Rate;
  -- effective RRC rate = Rate - RRC Unit Rate. Also: p_revenue_calc_from
  -- was accepted but never used here (every sibling deadband function
  -- branches on it) -- now wired the same way as compute_fixed_flat_db.
  FUNCTION compute_flat_flat_db(
    p_volume              NUMBER,
    p_rate                NUMBER,
    p_baseline            NUMBER,
    p_up_pct              NUMBER,
    p_dn_pct              NUMBER,
    p_arc_rate            NUMBER,
    p_rrc_rate            NUMBER,
    p_revenue_calc_from   VARCHAR2 DEFAULT 'Entered Volume',
    p_mbg_applicable      VARCHAR2 DEFAULT 'No',
    p_mbg                 NUMBER   DEFAULT NULL
  ) RETURN t_result IS
    r         t_result;
    v_up      NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo      NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_base    NUMBER := ROUND(p_baseline * p_rate, 2);
    v_ref_arc NUMBER;
    v_ref_rrc NUMBER;
    v_eff_arc NUMBER := NVL(p_rate,0) - NVL(p_arc_rate,0);
    v_eff_rrc NUMBER := NVL(p_rate,0) - NVL(p_rrc_rate,0);
    v_adj     NUMBER := 0;
  BEGIN
    v_ref_arc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_up END;
    v_ref_rrc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_lo END;
    IF p_volume > v_up THEN
      v_adj := ROUND((p_volume - v_ref_arc) * v_eff_arc, 2);
      r.zone_label := 'ARC';
      r.breakdown  := 'Base('||p_baseline||' x '||p_rate||')='||v_base||
                      ' + ARC('||(p_volume-v_ref_arc)||' x '||v_eff_arc||')='||v_adj;
    ELSIF p_volume < v_lo THEN
      v_adj := -ROUND((v_ref_rrc - p_volume) * v_eff_rrc, 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Base('||p_baseline||' x '||p_rate||')='||v_base||
                      ' - RRC('||(v_ref_rrc-p_volume)||' x '||v_eff_rrc||')='||ABS(v_adj);
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := 'Base='||v_base||' [within band '||v_lo||'-'||v_up||']';
    END IF;
    r.calculated_revenue := ROUND(v_base + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_flat_flat_db;

  -- Base is always baseline × rate when deadband is active.
  -- p_revenue_calc_from controls ARC/RRC reference point only, not base.
  FUNCTION compute_flat_tier_db(
    p_volume            NUMBER,
    p_rate              NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_tiers             t_tier_tab,
    p_range_based       VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result IS
    r         t_result;
    v_up      NUMBER := p_baseline*(1+NVL(p_up_pct,0)/100);
    v_lo      NUMBER := p_baseline*(1-NVL(p_dn_pct,0)/100);
    v_ref_arc NUMBER;
    v_ref_rrc NUMBER;
    v_adj     NUMBER := 0;
    v_units   NUMBER;
    v_eff_to  NUMBER;
    v_tier_rev NUMBER;
    v_bd      VARCHAR2(4000);
    v_base    NUMBER;
    i         PLS_INTEGER;
    v_is_arc  BOOLEAN;
    v_tiers        t_tier_tab;
    v_max_arc_pct  NUMBER;
    v_max_rrc_pct  NUMBER;
    v_width        NUMBER;
    v_n            NUMBER;
  BEGIN
    v_base := ROUND(p_baseline * p_rate, 2);

    IF p_volume > v_up THEN
      v_is_arc := TRUE;  r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN
      v_is_arc := FALSE; r.zone_label := 'RRC';
    ELSE
      r.zone_label         := 'Within Band';
      r.calculated_revenue := v_base;
      apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
      r.breakdown := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                          THEN p_baseline ELSE p_volume END ||
                     ' x '||p_rate||' = '||v_base||' [within band '||v_lo||'-'||v_up||']';
      RETURN r;
    END IF;

    v_ref_arc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_up END;
    v_ref_rrc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_lo END;

    -- Derive each tier's volume band from its % Change, since the UI never
    -- captures an explicit Volume From/To for ARC/RRC tiers (volume_from/
    -- volume_to always arrive NULL). % Change is validated at save time to be
    -- a whole multiple of Upside %/Downside %, so tier N covers the Nth
    -- baseline-width band beyond the deadband boundary:
    --   ARC tier N (pct = N x up_pct):  [v_up + (N-1)xwidth + 1, v_up + Nxwidth]
    --   RRC tier N (pct = N x dn_pct):  [v_lo - Nxwidth + 1,      v_lo - (N-1)xwidth]
    -- The highest-pct tier in each direction is left open-ended on its outer
    -- side (ARC: no upper cap; RRC: sentinel lower bound of 1, i.e. no floor)
    -- so volume beyond the last configured tier still bills at that tier's rate.
    v_tiers := p_tiers;
    i := v_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_tiers(i).volume_from IS NULL AND v_tiers(i).unit_rate_change_pct IS NOT NULL THEN
        IF v_tiers(i).direction = 'ARC' THEN
          v_max_arc_pct := GREATEST(NVL(v_max_arc_pct,0), v_tiers(i).unit_rate_change_pct);
        ELSIF v_tiers(i).direction = 'RRC' THEN
          v_max_rrc_pct := GREATEST(NVL(v_max_rrc_pct,0), v_tiers(i).unit_rate_change_pct);
        END IF;
      END IF;
      i := v_tiers.NEXT(i);
    END LOOP;

    i := v_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_tiers(i).volume_from IS NULL AND v_tiers(i).unit_rate_change_pct IS NOT NULL THEN
        IF v_tiers(i).direction = 'ARC' AND NVL(p_up_pct,0) > 0 THEN
          v_width := p_baseline * p_up_pct / 100;
          v_n     := ROUND(v_tiers(i).unit_rate_change_pct / p_up_pct);
          IF v_n >= 1 THEN
            v_tiers(i).volume_from := v_up + (v_n - 1) * v_width + 1;
            IF v_tiers(i).unit_rate_change_pct != v_max_arc_pct THEN
              v_tiers(i).volume_to := v_up + v_n * v_width;
            END IF;
          END IF;
        ELSIF v_tiers(i).direction = 'RRC' AND NVL(p_dn_pct,0) > 0 THEN
          v_width := p_baseline * p_dn_pct / 100;
          v_n     := ROUND(v_tiers(i).unit_rate_change_pct / p_dn_pct);
          IF v_n >= 1 THEN
            v_tiers(i).volume_to := v_lo - (v_n - 1) * v_width;
            IF v_tiers(i).unit_rate_change_pct = v_max_rrc_pct THEN
              v_tiers(i).volume_from := 1;
            ELSE
              v_tiers(i).volume_from := v_lo - v_n * v_width + 1;
            END IF;
          END IF;
        END IF;
      END IF;
      i := v_tiers.NEXT(i);
    END LOOP;

    -- When counting from Baseline Volume (rather than the deadband boundary),
    -- the zone between baseline and the boundary itself -- normally "free"
    -- inside the deadband -- must now be billed/credited at the plain Rate,
    -- since v_base only covers the baseline units, not the units between
    -- baseline and the boundary. Synthesize it as an extra tier so the
    -- existing matching loop below picks it up like any other tier.
    IF p_revenue_calc_from IN ('Baseline','Baseline Volume') THEN
      DECLARE
        v_next PLS_INTEGER := NVL(v_tiers.LAST, 0) + 1;
      BEGIN
        v_tiers(v_next).direction      := 'ARC';
        v_tiers(v_next).tier_no        := 0;
        v_tiers(v_next).tier_label     := 'Baseline Gap (ARC)';
        v_tiers(v_next).volume_from    := p_baseline + 1;
        v_tiers(v_next).volume_to      := v_up;
        v_tiers(v_next).tier_unit_rate := p_rate;
        v_tiers(v_next).tier_amount    := ROUND((v_up - p_baseline) * p_rate, 2);

        v_next := v_next + 1;
        v_tiers(v_next).direction      := 'RRC';
        v_tiers(v_next).tier_no        := 0;
        v_tiers(v_next).tier_label     := 'Baseline Gap (RRC)';
        v_tiers(v_next).volume_from    := v_lo + 1;
        v_tiers(v_next).volume_to      := p_baseline;
        v_tiers(v_next).tier_unit_rate := p_rate;
        v_tiers(v_next).tier_amount    := ROUND((p_baseline - v_lo) * p_rate, 2);
      END;
    END IF;

    i := v_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND v_tiers(i).direction = 'ARC' THEN
        IF p_range_based = 'Y' THEN
          IF p_volume >= v_tiers(i).volume_from AND
             (v_tiers(i).volume_to IS NULL OR p_volume <= v_tiers(i).volume_to) THEN
            v_tier_rev := ROUND(v_tiers(i).tier_amount, 2);
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd||v_tiers(i).tier_label||': range match => +'||v_tier_rev||CHR(10);
          END IF;
        ELSE
          IF v_tiers(i).volume_from IS NULL THEN
            v_eff_to   := NVL(v_tiers(i).volume_to, p_volume);
            v_units    := LEAST(p_volume, v_eff_to) - v_ref_arc;
            IF v_units > 0 THEN
              v_tier_rev := ROUND(v_units * v_tiers(i).tier_unit_rate, 2);
              v_adj := v_adj + v_tier_rev;
              v_bd  := v_bd||v_tiers(i).tier_label||': '||v_units||' x '||v_tiers(i).tier_unit_rate||' = +'||v_tier_rev||CHR(10);
            END IF;
          ELSIF v_tiers(i).volume_from >= v_ref_arc AND p_volume >= v_tiers(i).volume_from THEN
            v_eff_to   := NVL(v_tiers(i).volume_to, p_volume);
            v_units    := LEAST(p_volume, v_eff_to) - v_tiers(i).volume_from + 1;
            IF v_units > 0 THEN
              v_tier_rev := ROUND(v_units * v_tiers(i).tier_unit_rate, 2);
              v_adj := v_adj + v_tier_rev;
              v_bd  := v_bd||v_tiers(i).tier_label||': '||v_units||' x '||v_tiers(i).tier_unit_rate||' = +'||v_tier_rev||CHR(10);
            END IF;
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND v_tiers(i).direction = 'RRC' THEN
        IF p_range_based = 'Y' THEN
          IF p_volume >= v_tiers(i).volume_from AND
             (v_tiers(i).volume_to IS NULL OR p_volume <= v_tiers(i).volume_to) THEN
            v_tier_rev := ROUND(v_tiers(i).tier_amount, 2);
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||v_tiers(i).tier_label||': range match => -'||v_tier_rev||CHR(10);
          END IF;
        ELSE
          IF v_tiers(i).volume_from IS NULL THEN
            v_units := v_ref_rrc - p_volume;
          ELSE
            v_units := LEAST(NVL(v_tiers(i).volume_to, v_ref_rrc), v_ref_rrc)
                       - GREATEST(p_volume, v_tiers(i).volume_from - 1);
          END IF;
          IF v_units > 0 THEN
            v_tier_rev := ROUND(v_units * v_tiers(i).tier_unit_rate, 2);
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||v_tiers(i).tier_label||': '||v_units||' x '||v_tiers(i).tier_unit_rate||' = -'||v_tier_rev||CHR(10);
          END IF;
        END IF;
      END IF;
      i := v_tiers.NEXT(i);
    END LOOP;

    r.calculated_revenue := ROUND(v_base + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Base('||
                   CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                        THEN p_baseline ELSE p_volume END ||
                   ' x '||p_rate||')='||v_base||
                   ' (ref='||CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                                  THEN 'baseline' ELSE 'deadband' END||')'||CHR(10)||
                   v_bd||'Total = '||r.calculated_revenue;
    RETURN r;
  END compute_flat_tier_db;

  PROCEDURE compute_line (p_calc_line_id IN NUMBER) IS
    v_rc_line  oc_rc_vol_line%ROWTYPE;
    v_cl       oc_revenue_calc_line%ROWTYPE;
    v_slabs    t_slab_tab;
    v_tiers    t_tier_tab;
    v_res      t_result;
    v_i        PLS_INTEGER := 0;
    v_eval_vol NUMBER;
  BEGIN
    SELECT * INTO v_cl      FROM oc_revenue_calc_line WHERE line_id = p_calc_line_id;
    SELECT * INTO v_rc_line FROM oc_rc_vol_line        WHERE line_id = v_cl.rate_card_line_id;

    v_eval_vol := v_cl.accrued_volume;

    IF v_rc_line.quarterly_adhoc = 'Yes' THEN
      DECLARE v_cy NUMBER; v_cm NUMBER; v_pid NUMBER; BEGIN
        SELECT period_year, period_month, project_id
          INTO v_cy, v_cm, v_pid
          FROM oc_revenue_calc WHERE calc_id = v_cl.calc_id;
        SELECT NVL(SUM(cl2.accrued_volume), 0)
          INTO v_eval_vol
          FROM oc_revenue_calc_line cl2
          JOIN oc_revenue_calc      c2  ON cl2.calc_id = c2.calc_id
         WHERE cl2.rate_card_line_id = v_cl.rate_card_line_id
           AND c2.project_id         = v_pid
           AND c2.period_year        = v_cy
           AND CEIL(c2.period_month / 3) = CEIL(v_cm / 3);
      END;
    END IF;

    IF v_rc_line.deadband_applicable = 'Yes' THEN
      UPDATE oc_revenue_calc_line
         SET upper_boundary = v_rc_line.baseline_volume * (1 + NVL(v_rc_line.upside_pct,0)/100),
             lower_boundary = v_rc_line.baseline_volume * (1 - NVL(v_rc_line.downside_pct,0)/100)
       WHERE line_id = p_calc_line_id;
    END IF;

    IF v_rc_line.rate_type = 'Flat' THEN
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        v_res := compute_flat(v_eval_vol, v_rc_line.rate,
                              v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        v_res := compute_flat_flat_db(
          v_eval_vol, v_rc_line.rate, v_rc_line.baseline_volume,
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
          v_tiers(v_i).direction := t.direction; v_tiers(v_i).tier_no := t.tier_no;
          v_tiers(v_i).tier_label := t.tier_label; v_tiers(v_i).volume_from := t.volume_from;
          v_tiers(v_i).volume_to := t.volume_to; v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
          v_tiers(v_i).tier_unit_rate := t.tier_unit_rate; v_tiers(v_i).tier_amount := t.tier_amount;
        END LOOP;
        v_res := compute_flat_tier_db(
          v_eval_vol, v_rc_line.rate, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
          CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      END IF;

    ELSIF v_rc_line.rate_type = 'Slab Incremental' THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no := s.slab_no; v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to := s.volume_to; v_slabs(v_i).slab_rate := s.slab_rate;
      END LOOP;
      v_res := compute_slab_incr(v_eval_vol, v_slabs, v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Slab Bulk' THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no := s.slab_no; v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to := s.volume_to; v_slabs(v_i).slab_rate := s.slab_rate;
      END LOOP;
      v_res := compute_slab_bulk(v_eval_vol, v_slabs, v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Fixed Amount' THEN
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        v_res := compute_fixed_no_db(v_eval_vol, v_rc_line.fixed_amount,
                                     v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        v_res := compute_fixed_flat_db(
          v_eval_vol, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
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
          v_tiers(v_i).direction := t.direction; v_tiers(v_i).tier_no := t.tier_no;
          v_tiers(v_i).tier_label := t.tier_label; v_tiers(v_i).volume_from := t.volume_from;
          v_tiers(v_i).volume_to := t.volume_to; v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
          v_tiers(v_i).tier_unit_rate := t.tier_unit_rate; v_tiers(v_i).tier_amount := t.tier_amount;
        END LOOP;
        v_res := compute_fixed_tier_db(
          v_eval_vol, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
          CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      END IF;
    END IF;

    UPDATE oc_revenue_calc_line
       SET calculated_revenue   = v_res.calculated_revenue,
           final_billing_amount = v_res.final_billing_amount,
           mbg_override_flag    = v_res.mbg_override_flag,
           zone_label           = v_res.zone_label,
           breakdown_json       = v_res.breakdown
     WHERE line_id = p_calc_line_id;
  END compute_line;

  PROCEDURE compute_calc (p_calc_id IN NUMBER) IS
    v_total_calc NUMBER := 0; v_total_final NUMBER := 0;
  BEGIN
    FOR l IN (SELECT line_id FROM oc_revenue_calc_line WHERE calc_id = p_calc_id) LOOP
      compute_line(l.line_id);
    END LOOP;
    SELECT NVL(SUM(calculated_revenue),0), NVL(SUM(final_billing_amount),0)
      INTO v_total_calc, v_total_final
      FROM oc_revenue_calc_line WHERE calc_id = p_calc_id;
    UPDATE oc_revenue_calc
       SET total_calc_revenue  = v_total_calc,
           total_final_billing = v_total_final,
           updated_on          = SYSTIMESTAMP
     WHERE calc_id = p_calc_id;
  END compute_calc;

  PROCEDURE self_test IS
    v_pass PLS_INTEGER := 0; v_fail PLS_INTEGER := 0;
    v_r t_result; v_slabs t_slab_tab; v_tiers t_tier_tab; v_i PLS_INTEGER;
    PROCEDURE assert_eq(p_name VARCHAR2, p_got NUMBER, p_exp NUMBER) IS
    BEGIN
      IF ROUND(p_got,2) = ROUND(p_exp,2) THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('  PASS  '|| RPAD(p_name,60) ||' = '|| p_got);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('  FAIL  '|| RPAD(p_name,60) ||' got '|| p_got ||' expected '|| p_exp);
      END IF;
    END;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('PKG_OC_CALC -- self-test');
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');

    v_r := compute_flat(500,  12, 'Yes', 12000);
    assert_eq('Flat V=500  MBG=12000 (MBG kicks in)',           v_r.final_billing_amount, 12000);
    v_r := compute_flat(1500, 12, 'Yes', 12000);
    assert_eq('Flat V=1500 MBG=12000 (above MBG)',              v_r.final_billing_amount, 18000);

    -- NOTE: expected values below were recomputed for the Case 5b fix
    -- (ARC/RRC rate netted against Rate, revenue_calc_from now wired).
    -- Old values (52000/49000) matched the pre-fix bugs: raw arc/rrc rate
    -- used directly, and Baseline Volume silently ignored (always used
    -- v_up/v_lo regardless of this parameter).
    -- ARC: base=10000x5=50000; ref=baseline=10000 (fix); eff_rate=5-2=3 (fix)
    --      adj=(12000-10000)x3=6000 -> 56000
    v_r := compute_flat_flat_db(12000, 5, 10000, 10, 10, 2, 1, 'Baseline Volume');
    assert_eq('flat_flat_db BLVol ARC V=12000: 50000+(12000-10000)x3=56000', v_r.final_billing_amount, 56000);
    -- RRC: base=50000; ref=baseline=10000 (fix); eff_rate=5-1=4 (fix)
    --      adj=-(10000-8000)x4=-8000 -> 42000
    v_r := compute_flat_flat_db(8000,  5, 10000, 10, 10, 2, 1, 'Baseline Volume');
    assert_eq('flat_flat_db BLVol RRC V=8000: 50000-(10000-8000)x4=42000', v_r.final_billing_amount, 42000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Case 5b real config: Flat + Flat deadband, ARC/RRC Unit Rate');
    DBMS_OUTPUT.PUT_LINE('-- netted against Rate. Baseline=4000,Rate=50,Up=10%,Dn=5%,');
    DBMS_OUTPUT.PUT_LINE('-- ARC Unit Rate=11 (eff=39), RRC Unit Rate=12 (eff=38).');

    -- Deadband basis: V=4600, ref=v_up=4400, eff_arc=50-11=39
    --   200000 + (4600-4400)x39 = 207800
    v_r := compute_flat_flat_db(4600, 50, 4000, 10, 5, 11, 12, 'Deadband');
    assert_eq('Case 5b DBVol V=4600: 200000+200x39=207800', v_r.final_billing_amount, 207800);

    -- Baseline basis: V=4600, ref=baseline=4000, eff_arc=39
    --   200000 + (4600-4000)x39 = 223400
    v_r := compute_flat_flat_db(4600, 50, 4000, 10, 5, 11, 12, 'Baseline Volume');
    assert_eq('Case 5b BLVol V=4600: 200000+600x39=223400', v_r.final_billing_amount, 223400);

    -- Deadband basis: V=3500, ref=v_lo=3800, eff_rrc=50-12=38
    --   200000 - (3800-3500)x38 = 188600
    v_r := compute_flat_flat_db(3500, 50, 4000, 10, 5, 11, 12, 'Deadband');
    assert_eq('Case 5b DBVol V=3500: 200000-300x38=188600', v_r.final_billing_amount, 188600);

    -- Baseline basis: V=3500, ref=baseline=4000, eff_rrc=38
    --   200000 - (4000-3500)x38 = 181000
    v_r := compute_flat_flat_db(3500, 50, 4000, 10, 5, 11, 12, 'Baseline Volume');
    assert_eq('Case 5b BLVol V=3500: 200000-500x38=181000', v_r.final_billing_amount, 181000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Bug 1 fix: compute_fixed_flat_db BLVol ----');

    -- NOTE: expected values recomputed for the Case 4b fix (ARC/RRC Unit
    -- Rate netted against the new Rate parameter; Rate=50 matches the spec).
    -- Old values (17200/21600) used the raw arc_rate=11 directly; correct
    -- effective rate is 50-11=39.
    v_r := compute_fixed_flat_db(4600, 15000, 4000, 10, 5, 11, 12, 'Deadband', p_rate => 50);
    assert_eq('fixed_flat_db DBVol ARC: 15000+(4600-4400)x39=22800', v_r.final_billing_amount, 22800);

    v_r := compute_fixed_flat_db(4600, 15000, 4000, 10, 5, 11, 12, 'Baseline Volume', p_rate => 50);
    assert_eq('fixed_flat_db BLVol ARC: 15000+(4600-4000)x39=38400', v_r.final_billing_amount, 38400);

    v_r := compute_fixed_flat_db(3500, 15000, 4000, 10, 5, 11, 12, 'Deadband', 'Yes', 12000, 50);
    assert_eq('fixed_flat_db DBVol RRC: MBG applies',           v_r.final_billing_amount, 12000);

    v_r := compute_fixed_flat_db(3500, 15000, 4000, 10, 5, 11, 12, 'Baseline Volume', 'Yes', 12000, 50);
    assert_eq('fixed_flat_db BLVol RRC: 15000-19000=-4000 MBG',  v_r.final_billing_amount, 12000);

    -- Backward-compat check: caller that doesn't pass p_rate at all still
    -- compiles/runs (falls back to pre-fix un-netted rate, not a crash).
    v_r := compute_fixed_flat_db(4600, 15000, 4000, 10, 5, 11, 12, 'Deadband');
    assert_eq('fixed_flat_db no p_rate (back-compat): 15000+200x11=17200', v_r.final_billing_amount, 17200);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Bug 2 fix: compute_fixed_tier_db absolute matching --');
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=0;
      v_tiers(v_i).tier_label:='ARC T0'; v_tiers(v_i).volume_from:=4001;
      v_tiers(v_i).volume_to:=4400;      v_tiers(v_i).tier_unit_rate:=50;
      v_tiers(v_i).tier_amount:=NULL;    v_tiers(v_i).unit_rate_change_pct:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC T1'; v_tiers(v_i).volume_from:=4401;
      v_tiers(v_i).volume_to:=4800;      v_tiers(v_i).tier_unit_rate:=45;
      v_tiers(v_i).tier_amount:=NULL;    v_tiers(v_i).unit_rate_change_pct:=NULL;

    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('fixed_tier_db DBVol ARC: 15000+200x45=24000',   v_r.final_billing_amount, 24000);

    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume');
    assert_eq('fixed_tier_db BLVol ARC: 15000+20000+9000=44000',v_r.final_billing_amount, 44000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Bug 4 fix: compute_flat_tier_db base = baseline x rate --');

    -- DBVol: base=4000×50=200000 (baseline); Tier1 only: 200×45=9000 → 209000
    v_r := compute_flat_tier_db(4600, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('flat_tier_db DBVol ARC: 4000x50+200x45=209000', v_r.final_billing_amount, 209000);

    -- NOTE: the old "BLVol" case for compute_flat_tier_db that used to live here
    -- relied on this v_tiers array's hand-crafted 'ARC T0' (4001-4400) to model
    -- the baseline-to-boundary gap. compute_flat_tier_db now synthesizes that
    -- gap automatically, so reusing a manual T0 here would double-count it.
    -- See the "Case 5a, Revenue Calc From = Baseline Volume" block below for
    -- the equivalent, correctly-superseding assertion.

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- NULL volume_from: tiers without volume boundaries --');
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC Tier 1'; v_tiers(v_i).volume_from:=NULL;
      v_tiers(v_i).volume_to:=NULL;           v_tiers(v_i).tier_unit_rate:=45;
      v_tiers(v_i).tier_amount:=NULL;         v_tiers(v_i).unit_rate_change_pct:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='RRC Tier 1'; v_tiers(v_i).volume_from:=NULL;
      v_tiers(v_i).volume_to:=NULL;           v_tiers(v_i).tier_unit_rate:=40;
      v_tiers(v_i).tier_amount:=NULL;         v_tiers(v_i).unit_rate_change_pct:=NULL;

    -- Vol=5000 > v_up=4400(DBVol); v_units=5000-4400=600; base=4000x50=200000; +600x45=27000 → 227000
    v_r := compute_flat_tier_db(5000, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('flat_tier_db NULL vf ARC: 200000+600x45=227000',   v_r.final_billing_amount, 227000);

    -- Vol=3500 < v_lo=3800(DBVol); v_units=3800-3500=300; base=200000; -300x40=12000 → 188000
    v_r := compute_flat_tier_db(3500, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('flat_tier_db NULL vf RRC: 200000-300x40=188000',   v_r.final_billing_amount, 188000);

    -- fixed: Vol=5000 > v_up=4400; v_units=600; 15000+600x45=42000
    v_r := compute_fixed_tier_db(5000, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('fixed_tier_db NULL vf ARC: 15000+600x45=42000',    v_r.final_billing_amount, 42000);

    -- fixed: Vol=3500 < v_lo=3800; v_units=300; 15000-300x40=3000
    v_r := compute_fixed_tier_db(3500, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('fixed_tier_db NULL vf RRC: 15000-300x40=3000',     v_r.final_billing_amount, 3000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Case 5a real config: 3 ARC + 3 RRC tiers, only % Change');
    DBMS_OUTPUT.PUT_LINE('-- set (Volume From/To NULL) -- exactly what the Rate Card');
    DBMS_OUTPUT.PUT_LINE('-- screen actually saves. Expected values are the spec sheet''s.');
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_unit_rate:=45;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='ARC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=20;
      v_tiers(v_i).tier_unit_rate:=40;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='ARC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=30;
      v_tiers(v_i).tier_unit_rate:=35;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='RRC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=5;
      v_tiers(v_i).tier_unit_rate:=47.5;     v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='RRC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_unit_rate:=45;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='RRC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=15;
      v_tiers(v_i).tier_unit_rate:=42.5;     v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;

    -- V=4600: 200 units into ARC Tier 1 only -> 200000 + 200x45 = 209000
    v_r := compute_flat_tier_db(4600, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('Case 5a V=4600: 200000+200x45=209000',            v_r.final_billing_amount, 209000);

    -- V=4900: 400 units in Tier1 + 100 in Tier2 -> 200000 + 400x45 + 100x40 = 222000
    v_r := compute_flat_tier_db(4900, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('Case 5a V=4900: 200000+400x45+100x40=222000',     v_r.final_billing_amount, 222000);

    -- V=3700: 100 units short into RRC Tier 1 only -> 200000 - 100x47.5 = 195250
    v_r := compute_flat_tier_db(3700, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('Case 5a V=3700: 200000-100x47.5=195250',          v_r.final_billing_amount, 195250);

    -- V=3500: 200 units in RRC Tier1 + 100 in RRC Tier2 -> 200000 - 200x47.5 - 100x45 = 186000
    v_r := compute_flat_tier_db(3500, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('Case 5a V=3500: 200000-200x47.5-100x45=186000',   v_r.final_billing_amount, 186000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Case 5a, Revenue Calc From = Baseline Volume: baseline-to-');
    DBMS_OUTPUT.PUT_LINE('-- boundary gap now billed/credited at Rate (synthetic tier).');

    -- V=4600 BLVol: base=200000 + gap(400x50=20000) + Tier1 portion(200x45=9000) = 229000
    v_r := compute_flat_tier_db(4600, 50, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume');
    assert_eq('Case 5a BLVol V=4600: 200000+400x50+200x45=229000', v_r.final_billing_amount, 229000);

    -- V=3500 BLVol: base=200000 - gap(200x50=10000) - Tier1(200x47.5=9500) - Tier2(100x45=4500) = 176000
    v_r := compute_flat_tier_db(3500, 50, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume');
    assert_eq('Case 5a BLVol V=3500: 200000-200x50-200x47.5-100x45=176000', v_r.final_billing_amount, 176000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Case 5c real config: Flat + Tier Range Based, Deadband basis.');
    DBMS_OUTPUT.PUT_LINE('-- Bulk match -- whichever tier vol falls in pays its flat amount');
    DBMS_OUTPUT.PUT_LINE('-- (not per-unit). Same tier-band derivation as Case 5a, already');
    DBMS_OUTPUT.PUT_LINE('-- fixed -- these assertions confirm no further change is needed');
    DBMS_OUTPUT.PUT_LINE('-- for the Deadband-basis case.');
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_amount:=500;         v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='ARC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=20;
      v_tiers(v_i).tier_amount:=1800;        v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='ARC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=30;
      v_tiers(v_i).tier_amount:=3000;        v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='RRC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=5;
      v_tiers(v_i).tier_amount:=500;         v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='RRC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_amount:=1800;        v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='RRC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=15;
      v_tiers(v_i).tier_amount:=3000;        v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;

    -- V=4600: falls in ARC Tier1's band [4401,4800] -> flat amount 500
    v_r := compute_flat_tier_db(4600, 50, 4000, 10, 5, v_tiers, 'Y', 'Deadband');
    assert_eq('Case 5c DBVol V=4600: 200000+500=200500',         v_r.final_billing_amount, 200500);

    -- V=4900: falls in ARC Tier2's band [4801,5200] -> flat amount 1800
    v_r := compute_flat_tier_db(4900, 50, 4000, 10, 5, v_tiers, 'Y', 'Deadband');
    assert_eq('Case 5c DBVol V=4900: 200000+1800=201800',        v_r.final_billing_amount, 201800);

    -- V=6000: falls in ARC Tier3's band [5201,+inf) -> flat amount 3000
    v_r := compute_flat_tier_db(6000, 50, 4000, 10, 5, v_tiers, 'Y', 'Deadband');
    assert_eq('Case 5c DBVol V=6000: 200000+3000=203000',        v_r.final_billing_amount, 203000);

    -- V=3700: falls in RRC Tier1's band [3601,3800] -> credit 500
    v_r := compute_flat_tier_db(3700, 50, 4000, 10, 5, v_tiers, 'Y', 'Deadband');
    assert_eq('Case 5c DBVol V=3700: 200000-500=199500',         v_r.final_billing_amount, 199500);

    -- V=3500: falls in RRC Tier2's band [3401,3600] -> credit 1800
    v_r := compute_flat_tier_db(3500, 50, 4000, 10, 5, v_tiers, 'Y', 'Deadband');
    assert_eq('Case 5c DBVol V=3500: 200000-1800=198200',        v_r.final_billing_amount, 198200);

    -- V=3000: falls in RRC Tier3's band (-inf,3400] -> credit 3000
    v_r := compute_flat_tier_db(3000, 50, 4000, 10, 5, v_tiers, 'Y', 'Deadband');
    assert_eq('Case 5c DBVol V=3000: 200000-3000=197000',        v_r.final_billing_amount, 197000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Case 4a real config: Fixed Amount + Tier Based, same 3 ARC +');
    DBMS_OUTPUT.PUT_LINE('-- 3 RRC tiers as Case 5a, only % Change set (as the Rate Card');
    DBMS_OUTPUT.PUT_LINE('-- screen actually saves). Fixed=15000, MBG=12000.');
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_unit_rate:=45;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='ARC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=20;
      v_tiers(v_i).tier_unit_rate:=40;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='ARC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=30;
      v_tiers(v_i).tier_unit_rate:=35;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='RRC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=5;
      v_tiers(v_i).tier_unit_rate:=47.5;     v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='RRC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_unit_rate:=45;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='RRC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=15;
      v_tiers(v_i).tier_unit_rate:=42.5;     v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;

    -- V=4600: 200 units into ARC Tier 1 only -> 15000 + 200x45 = 24000
    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4a V=4600: 15000+200x45=24000',              v_r.final_billing_amount, 24000);

    -- V=4900: 400 in Tier1 + 100 in Tier2 -> 15000 + 400x45 + 100x40 = 37000
    v_r := compute_fixed_tier_db(4900, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4a V=4900: 15000+400x45+100x40=37000',       v_r.final_billing_amount, 37000);

    -- V=6000: 400 Tier1 + 400 Tier2 + 800 Tier3 -> 15000+400x45+400x40+800x35=77000
    v_r := compute_fixed_tier_db(6000, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4a V=6000: 15000+400x45+400x40+800x35=77000', v_r.final_billing_amount, 77000);

    -- V=3700: 100 short into RRC Tier1 only -> 15000-100x47.5=10250, MBG floors to 12000
    v_r := compute_fixed_tier_db(3700, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4a V=3700: 15000-100x47.5=10250 -> MBG 12000', v_r.final_billing_amount, 12000);

    -- V=3500: 200 RRC Tier1 + 100 RRC Tier2 -> 15000-200x47.5-100x45=1000, MBG floors to 12000
    v_r := compute_fixed_tier_db(3500, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4a V=3500: 15000-200x47.5-100x45=1000 -> MBG 12000', v_r.final_billing_amount, 12000);

    -- V=3000: 200 Tier1 + 200 Tier2 + 400 Tier3 -> 15000-200x47.5-200x45-400x42.5=-20500, MBG floors to 12000
    v_r := compute_fixed_tier_db(3000, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4a V=3000: 15000-200x47.5-200x45-400x42.5=-20500 -> MBG 12000', v_r.final_billing_amount, 12000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Case 4a2, Revenue Calc From = Baseline Volume: tier ladder');
    DBMS_OUTPUT.PUT_LINE('-- re-anchored to Baseline so Tier 1 absorbs the baseline-to-');
    DBMS_OUTPUT.PUT_LINE('-- boundary gap at its own rate. 4 ARC + 4 RRC tiers, using the');
    DBMS_OUTPUT.PUT_LINE('-- EXACT tier_no/% Change values from the real rate card that');
    DBMS_OUTPUT.PUT_LINE('-- exposed this bug live -- note tier_no 0 and 1 deliberately');
    DBMS_OUTPUT.PUT_LINE('-- share the same % Change (10) -- position must come from');
    DBMS_OUTPUT.PUT_LINE('-- tier_no order, not from dividing % Change by Upside %.');
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=0;
      v_tiers(v_i).tier_label:='ARC Tier 0'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_unit_rate:=50;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_unit_rate:=45;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='ARC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=20;
      v_tiers(v_i).tier_unit_rate:=40;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='ARC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=30;
      v_tiers(v_i).tier_unit_rate:=35;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=0;
      v_tiers(v_i).tier_label:='RRC Tier 0'; v_tiers(v_i).unit_rate_change_pct:=5;
      v_tiers(v_i).tier_unit_rate:=50;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='RRC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=5;
      v_tiers(v_i).tier_unit_rate:=47.5;     v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='RRC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_unit_rate:=45;       v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='RRC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=15;
      v_tiers(v_i).tier_unit_rate:=42.5;     v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;

    -- MBG=Yes/12000 per the spec sheet's Case 4a header (shared by 4a1 and
    -- 4a2) -- the sheet's "Total billing Amount" cell for V=3700 literally
    -- shows the raw 250, but its own Remarks column explicitly says "since
    -- MBG is 12,000, this should be the billing amount", exactly mirroring
    -- the 4a1/Deadband-basis V=3700 row above (raw 10250, remark -> MBG
    -- 12000, asserted as 12000). Same interpretation applied here.
    -- V=4600 BLVol: Tier0[4001,4400] 400x50=20000 + Tier1[4401,4800] 200x45=9000 -> 15000+29000=44000
    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4a2 BLVol V=4600: 15000+400x50+200x45=44000',   v_r.final_billing_amount, 44000);

    -- V=4900 BLVol: Tier0 400x50=20000 + Tier1 400x45=18000 + Tier2[4801,5200] 100x40=4000 -> 15000+42000=57000
    v_r := compute_fixed_tier_db(4900, 15000, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4a2 BLVol V=4900: 15000+400x50+400x45+100x40=57000', v_r.final_billing_amount, 57000);

    -- V=6000 BLVol: Tier0 20000 + Tier1 18000 + Tier2 400x40=16000 + Tier3[5201,+inf) 800x35=28000 -> 97000
    v_r := compute_fixed_tier_db(6000, 15000, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4a2 BLVol V=6000: 15000+400x50+400x45+400x40+800x35=97000', v_r.final_billing_amount, 97000);

    -- V=3700 BLVol: RRC Tier0[3801,4000] 200x50=10000 + RRC Tier1[3601,3800] 100x47.5=4750
    -- -> 15000-14750=250, MBG floors to 12000
    v_r := compute_fixed_tier_db(3700, 15000, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4a2 BLVol V=3700: 15000-200x50-100x47.5=250 -> MBG 12000', v_r.final_billing_amount, 12000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Case 4c: Fixed Amount + Tier Range Based (bulk match --');
    DBMS_OUTPUT.PUT_LINE('-- whichever tier the volume falls in pays its flat amount,');
    DBMS_OUTPUT.PUT_LINE('-- not per-unit). No prior self-test coverage for this case --');
    DBMS_OUTPUT.PUT_LINE('-- both bases verified here to work via the same tier-band');
    DBMS_OUTPUT.PUT_LINE('-- derivation used by Case 4a/4a2 (this migration''s fix).');
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_amount:=500;         v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='ARC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=20;
      v_tiers(v_i).tier_amount:=1800;        v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='ARC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=30;
      v_tiers(v_i).tier_amount:=3000;        v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='RRC Tier 1'; v_tiers(v_i).unit_rate_change_pct:=5;
      v_tiers(v_i).tier_amount:=500;         v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=2;
      v_tiers(v_i).tier_label:='RRC Tier 2'; v_tiers(v_i).unit_rate_change_pct:=10;
      v_tiers(v_i).tier_amount:=1800;        v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=3;
      v_tiers(v_i).tier_label:='RRC Tier 3'; v_tiers(v_i).unit_rate_change_pct:=15;
      v_tiers(v_i).tier_amount:=3000;        v_tiers(v_i).volume_from:=NULL; v_tiers(v_i).volume_to:=NULL;

    -- Deadband basis (4c1): tiers anchored at v_up/v_lo (unchanged by this migration)
    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'Y', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4c1 DBVol V=4600: falls in ARC T1[4401,4800] -> 15000+500=15500', v_r.final_billing_amount, 15500);
    v_r := compute_fixed_tier_db(4900, 15000, 4000, 10, 5, v_tiers, 'Y', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4c1 DBVol V=4900: falls in ARC T2[4801,5200] -> 15000+1800=16800', v_r.final_billing_amount, 16800);
    v_r := compute_fixed_tier_db(6000, 15000, 4000, 10, 5, v_tiers, 'Y', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4c1 DBVol V=6000: falls in ARC T3[5201,+inf) -> 15000+3000=18000', v_r.final_billing_amount, 18000);
    v_r := compute_fixed_tier_db(3700, 15000, 4000, 10, 5, v_tiers, 'Y', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4c1 DBVol V=3700: falls in RRC T1[3600,3799] -> 15000-500=14500', v_r.final_billing_amount, 14500);
    v_r := compute_fixed_tier_db(3500, 15000, 4000, 10, 5, v_tiers, 'Y', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4c1 DBVol V=3500: falls in RRC T2[3400,3599] -> 15000-1800=13200', v_r.final_billing_amount, 13200);
    v_r := compute_fixed_tier_db(3000, 15000, 4000, 10, 5, v_tiers, 'Y', 'Deadband', 'Yes', 12000);
    assert_eq('Case 4c1 DBVol V=3000: falls in RRC T3(-inf,3399] -> 15000-3000=12000', v_r.final_billing_amount, 12000);

    -- Baseline basis (4c2): tier ladder re-anchored to Baseline (this migration's fix) --
    -- volume 4600 now falls in ARC T2 (1800), not T1 (500), since T1 shifted to [4001,4400].
    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'Y', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4c2 BLVol V=4600: falls in ARC T2[4401,4800] -> 15000+1800=16800', v_r.final_billing_amount, 16800);
    v_r := compute_fixed_tier_db(4900, 15000, 4000, 10, 5, v_tiers, 'Y', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4c2 BLVol V=4900: falls in ARC T3[4801,+inf) -> 15000+3000=18000', v_r.final_billing_amount, 18000);
    v_r := compute_fixed_tier_db(6000, 15000, 4000, 10, 5, v_tiers, 'Y', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4c2 BLVol V=6000: falls in ARC T3[4801,+inf) -> 15000+3000=18000', v_r.final_billing_amount, 18000);
    v_r := compute_fixed_tier_db(3700, 15000, 4000, 10, 5, v_tiers, 'Y', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4c2 BLVol V=3700: falls in RRC T2[3601,3800] -> 15000-1800=13200', v_r.final_billing_amount, 13200);
    v_r := compute_fixed_tier_db(3500, 15000, 4000, 10, 5, v_tiers, 'Y', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4c2 BLVol V=3500: falls in RRC T3(-inf,3600] -> 15000-3000=12000', v_r.final_billing_amount, 12000);
    v_r := compute_fixed_tier_db(3000, 15000, 4000, 10, 5, v_tiers, 'Y', 'Baseline Volume', 'Yes', 12000);
    assert_eq('Case 4c2 BLVol V=3000: falls in RRC T3(-inf,3600] -> 15000-3000=12000', v_r.final_billing_amount, 12000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('======================================================');
    IF v_fail = 0 THEN
      DBMS_OUTPUT.PUT_LINE('SELF-TEST PASSED: '|| v_pass ||'/'|| v_pass ||' scenarios');
    ELSE
      DBMS_OUTPUT.PUT_LINE('SELF-TEST FAILED: '|| v_fail ||' of '||(v_pass+v_fail)||' scenarios');
    END IF;
    DBMS_OUTPUT.PUT_LINE('======================================================');
  END self_test;

END pkg_oc_calc;
/
SHOW ERRORS

PROMPT
PROMPT ── Run self-test to verify ──────────────────────────────────────
PROMPT    SET SERVEROUTPUT ON
PROMPT    EXEC pkg_oc_calc.self_test;
PROMPT
PROMPT ============================================================
PROMPT  70_fix_fixed_tier_db_baseline_gap.sql complete.
PROMPT ============================================================
