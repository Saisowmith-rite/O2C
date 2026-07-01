--==============================================================
-- migrations/58_accrual_volume_revenue_endpoint.sql
-- O2C Platform — server-side Volume revenue for the Accrual (uses PKG_OC_CALC)
--
-- Instead of approximating volume billing in the browser, the Accrual Detail's
-- Volume Revenue tab now computes revenue in the DB with the SAME engine the
-- estimation uses (PKG_OC_CALC — all 10 volume cases: Flat / Slab Incremental /
-- Slab Bulk / Fixed Amount ± Flat|Tier|Range deadband / MBG floor).
--
-- [1] FUNCTION oc_rc_vol_line_revenue(rc_line_id, volume) → billed amount.
--     Same dispatch as pkg_oc_calc.compute_line, but the volume is supplied by
--     the caller (the PM's entered actual/estimated volume) instead of a stored
--     accrued_volume, and config is read straight from the rate-card line.
-- [2] POST oc/accrual/volume-revenue — batch: [{rateCardLineId, actualVolume,
--     estimatedVolume}] → [{rateCardLineId, actualRevenue, estimatedRevenue}].
--
-- Idempotent. Depends on: core/05_pkg_calc, models/volume/01 (oc_rc_vol_line /
--   _slab / _tier), accrual ORDS module (oc.accrual).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- [1] oc_rc_vol_line_revenue(rc_line_id, volume)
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

PROMPT -- [2] POST oc/accrual/volume-revenue (batch)
BEGIN
  BEGIN ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'volume-revenue');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.accrual', p_pattern => 'volume-revenue', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body CLOB := :body_text;
  l_out  CLOB := '';
BEGIN
  FOR r IN (
    SELECT rate_card_line_id, actual_volume, estimated_volume
      FROM JSON_TABLE(l_body, '$.items[*]' COLUMNS (
             rate_card_line_id NUMBER PATH '$.rateCardLineId',
             actual_volume     NUMBER PATH '$.actualVolume',
             estimated_volume  NUMBER PATH '$.estimatedVolume'))
  ) LOOP
    IF l_out IS NOT NULL AND LENGTH(l_out) > 0 THEN l_out := l_out || ','; END IF;
    l_out := l_out || '{"rateCardLineId":' || r.rate_card_line_id ||
             ',"actualRevenue":'    || NVL(TO_CHAR(oc_rc_vol_line_revenue(r.rate_card_line_id, r.actual_volume)),    'null') ||
             ',"estimatedRevenue":' || NVL(TO_CHAR(oc_rc_vol_line_revenue(r.rate_card_line_id, r.estimated_volume)), 'null') || '}';
  END LOOP;
  :status_code := 200;
  HTP.P('{"items":[' || l_out || ']}');
EXCEPTION WHEN OTHERS THEN
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST oc/accrual/volume-revenue defined.');
END;
/

PROMPT >> 58_accrual_volume_revenue_endpoint.sql complete.
