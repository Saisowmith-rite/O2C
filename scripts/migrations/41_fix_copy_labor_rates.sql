--==============================================================
-- migrations/41_fix_copy_labor_rates.sql
-- O2C Platform — Copy rate card: include Labour Rates on all models
--
-- POST /oc/ratecards/:id/copy copied oc_rc_labor_line only inside the
-- ELSIF revenue_model = 'Labor / T&M' branch. Labour Rates on Volume /
-- Capacity / Milestone cards also live in oc_rc_labor_line (synced via
-- :id/labor-lines/sync — see features/labor_rates_all_models), so the
-- copied card came up with an empty Labour Rates tab. The per-rate-card
-- oc_rc_uom_billable overrides were never copied for any model either.
--
-- This redefines the :id/copy handler: model-specific line copy stays
-- as-is; oc_rc_labor_line and oc_rc_uom_billable are now copied
-- unconditionally. Idempotent (DEFINE_HANDLER replaces). Safe to re-run.
--
-- models/volume/02_ords.sql and cumulative_scripts/05_ords.sql carry the
-- same fix — running either full rebuild after this is harmless.
-- Depends on: models/volume/02_ords.sql (oc.ratecard module),
--             models/tm/02_billable_hours.sql, models/tm/03_labor_lines.sql.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] Redefine POST /oc/ratecards/:id/copy
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/copy');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/copy', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_new  NUMBER;
  l_src  oc_rate_card%ROWTYPE;
BEGIN
  SELECT * INTO l_src FROM oc_rate_card WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    revenue_model, uom, estimated_revenue,
    effective_start_date, effective_end_date,
    contract_start_date,  contract_end_date)
  VALUES (
    l_src.client_id, l_src.opportunity_name, l_src.opportunity_id,
    l_src.currency_code, l_src.contract_number,
    'Draft', 1, l_user,
    l_src.revenue_model, l_src.uom, l_src.estimated_revenue,
    l_src.effective_start_date, l_src.effective_end_date,
    l_src.contract_start_date,  l_src.contract_end_date)
  RETURNING rate_card_id INTO l_new;

  IF NVL(l_src.revenue_model,'Volume') = 'Volume' THEN
    INSERT INTO oc_rc_vol_line (
      rate_card_id, line_no, item_id, unit_id,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc,
      effective_start_date, effective_end_date,
      location,
      created_by, created_on)
    SELECT l_new, line_no, item_id, unit_id,
           rate_type, rate, fixed_amount,
           mbg_applicable, mbg_amount,
           deadband_applicable, deadband_type,
           baseline_volume, upside_pct, downside_pct,
           arc_unit_rate, rrc_unit_rate,
           revenue_calc_from, quarterly_adhoc,
           effective_start_date, effective_end_date,
           location,
           l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line WHERE rate_card_id = :id;

    INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
    SELECT nl.line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_slab  s ON s.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

    INSERT INTO oc_rc_vol_tier (
      line_id, direction, tier_no, tier_label,
      unit_rate_change_pct, tier_unit_rate, tier_amount,
      volume_from, volume_to, created_by, created_on)
    SELECT nl.line_id, t.direction, t.tier_no, t.tier_label,
           t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
           t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_tier  t ON t.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

    INSERT INTO oc_rc_vol_line_location (line_id, country_id, created_by, created_on)
    SELECT nl.line_id, loc.country_id, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_line_location loc ON loc.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Capacity' THEN
    INSERT INTO oc_rc_milestone (
      rate_card_id, line_no, milestone_name, target_date,
      fixed_amount, created_by, created_on)
    SELECT l_new, line_no, milestone_name, target_date,
           fixed_amount, l_user, SYSTIMESTAMP
      FROM oc_rc_milestone WHERE rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Milestone' THEN
    INSERT INTO oc_rc_milestone (
      rate_card_id, line_no, milestone_name, target_date,
      fixed_amount, sign_off_definition, impact,
      percent_of_total, accrual_status, created_by, created_on)
    SELECT l_new, line_no, milestone_name, target_date,
           fixed_amount, sign_off_definition, impact,
           percent_of_total, accrual_status, l_user, SYSTIMESTAMP
      FROM oc_rc_milestone WHERE rate_card_id = :id;
  END IF;

  -- Labour rates exist on every model: primary lines on Labor / T&M cards,
  -- Labour Rates tab on Volume / Capacity / Milestone cards — copy them
  -- regardless of revenue model.
  INSERT INTO oc_rc_labor_line (
    rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
    country, uom, uom_bill_rate, bill_rate_per_hour,
    effective_start_date, effective_end_date, created_by, created_on)
  SELECT l_new, line_no, role_catalogue_id, role_name, band_grade,
         country, uom, uom_bill_rate, bill_rate_per_hour,
         effective_start_date, effective_end_date, l_user, SYSTIMESTAMP
    FROM oc_rc_labor_line WHERE rate_card_id = :id;

  -- Per-rate-card UOM billable-hours overrides feed the bill_rate_per_hour
  -- derivation when labour lines are edited later — copy them with the card.
  INSERT INTO oc_rc_uom_billable (rate_card_id, country, billable_hours, created_by, created_on)
  SELECT l_new, country, billable_hours, l_user, SYSTIMESTAMP
    FROM oc_rc_uom_billable WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (l_new, 'Copy', NULL, 'Draft', l_user, 'Copied from rate_card_id=' || :id);

  COMMIT;
  :status_code := 201;
  HTP.P('{"rateCardId":' || l_new || ',"status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/41_fix_copy_labor_rates.sql complete.
PROMPT >> POST /oc/ratecards/:id/copy now copies oc_rc_labor_line and
PROMPT >> oc_rc_uom_billable for every revenue model.
PROMPT ============================================================
