--==============================================================
-- 26b_fix_post_put_handlers.sql
-- Fixes the two handlers that failed in 26_remove_client_name.sql:
--   [2/4] POST /oc/ratecards/create  (wrong pattern used in 26)
--   [3/4] PUT  /oc/ratecards/:id     (re-run 20_oc_ratecard_update.sql)
--
-- Run this AFTER 26_remove_client_name.sql.
-- client_name column is already dropped at this point.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Redeploy POST /oc/ratecards/create (client_name removed)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => 'create',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'~
DECLARE
  l_body    CLOB := :body_text;
  l_user    VARCHAR2(100):= JSON_VALUE(l_body,'$.createdBy');
  l_rc_id   NUMBER;
  l_rc_num  VARCHAR2(40);
  l_line_id NUMBER;
  l_status  VARCHAR2(20) := 'Draft';
  l_eff_start DATE := NULL;
  l_eff_end   DATE := NULL;
  l_eff_start_str VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveStartDate');
  l_eff_end_str   VARCHAR2(50) := JSON_VALUE(l_body,'$.effectiveEndDate');
BEGIN
  IF l_eff_start_str IS NOT NULL THEN
    l_eff_start := TO_DATE(SUBSTR(l_eff_start_str, 1, 10), 'YYYY-MM-DD');
  END IF;
  IF l_eff_end_str IS NOT NULL THEN
    l_eff_end := TO_DATE(SUBSTR(l_eff_end_str, 1, 10), 'YYYY-MM-DD');
  END IF;

  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    effective_start_date, effective_end_date)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
    JSON_VALUE(l_body,'$.opportunityName'),
    JSON_VALUE(l_body,'$.opportunityId'),
    JSON_VALUE(l_body,'$.currencyCode'),
    JSON_VALUE(l_body,'$.contractNumber'),
    l_status, 1, l_user,
    l_eff_start, l_eff_end)
  RETURNING rate_card_id, rate_card_number INTO l_rc_id, l_rc_num;

  FOR ln IN (
    SELECT *
      FROM JSON_TABLE(l_body, '$.lines[*]'
        COLUMNS (
          line_no             NUMBER         PATH '$.lineNo',
          item_id             NUMBER         PATH '$.itemId',
          item_name           VARCHAR2(150)  PATH '$.itemName',
          unit_id             NUMBER         PATH '$.unitId',
          unit_name           VARCHAR2(100)  PATH '$.unitName',
          rate_type           VARCHAR2(30)   PATH '$.rateType',
          rate                NUMBER         PATH '$.rate',
          fixed_amount        NUMBER         PATH '$.fixedAmount',
          mbg_applicable      VARCHAR2(3)    PATH '$.mbgApplicable',
          mbg_amount          NUMBER         PATH '$.mbgAmount',
          deadband_applicable VARCHAR2(3)    PATH '$.deadbandApplicable',
          deadband_type       VARCHAR2(30)   PATH '$.deadbandType',
          baseline_volume     NUMBER         PATH '$.baselineVolume',
          upside_pct          NUMBER         PATH '$.upsidePct',
          downside_pct        NUMBER         PATH '$.downsidePct',
          arc_unit_rate       NUMBER         PATH '$.arcUnitRate',
          rrc_unit_rate       NUMBER         PATH '$.rrcUnitRate',
          revenue_calc_from   VARCHAR2(30)   PATH '$.revenueCalcFrom',
          quarterly_adhoc     VARCHAR2(3)    PATH '$.quarterlyAdhoc',
          eff_start_str       VARCHAR2(50)   PATH '$.effectiveStartDate',
          eff_end_str         VARCHAR2(50)   PATH '$.effectiveEndDate',
          slabs_json          CLOB FORMAT JSON PATH '$.slabs',
          tiers_json          CLOB FORMAT JSON PATH '$.tiers'))
  ) LOOP
    INSERT INTO oc_rate_card_line (
      rate_card_id, line_no, item_id, item_name, unit_id, unit_name,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc,
      effective_start_date, effective_end_date)
    VALUES (l_rc_id, ln.line_no, ln.item_id, ln.item_name, ln.unit_id, ln.unit_name,
            ln.rate_type, ln.rate, ln.fixed_amount,
            ln.mbg_applicable, ln.mbg_amount,
            ln.deadband_applicable, ln.deadband_type,
            ln.baseline_volume, ln.upside_pct, ln.downside_pct,
            ln.arc_unit_rate, ln.rrc_unit_rate,
            ln.revenue_calc_from, ln.quarterly_adhoc,
            CASE WHEN ln.eff_start_str IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10), 'YYYY-MM-DD') END,
            CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                 ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10), 'YYYY-MM-DD') END)
    RETURNING line_id INTO l_line_id;

    IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
      INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate)
      SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate
        FROM JSON_TABLE(ln.slabs_json, '$[*]'
             COLUMNS (slab_no     NUMBER PATH '$.slabNo',
                      volume_from NUMBER PATH '$.volumeFrom',
                      volume_to   NUMBER PATH '$.volumeTo',
                      slab_rate   NUMBER PATH '$.slabRate')) s;
    END IF;

    IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
      INSERT INTO oc_rate_card_tier (
        line_id, direction, tier_no, tier_label,
        unit_rate_change_pct, tier_unit_rate, tier_amount,
        volume_from, volume_to)
      SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
             t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
             t.volume_from, t.volume_to
        FROM JSON_TABLE(ln.tiers_json, '$[*]'
             COLUMNS (direction            VARCHAR2(3)   PATH '$.direction',
                      tier_no              NUMBER        PATH '$.tierNo',
                      tier_label           VARCHAR2(30)  PATH '$.tierLabel',
                      unit_rate_change_pct NUMBER        PATH '$.unitRateChangePct',
                      tier_unit_rate       NUMBER        PATH '$.tierUnitRate',
                      tier_amount          NUMBER        PATH '$.tierAmount',
                      volume_from          NUMBER        PATH '$.volumeFrom',
                      volume_to            NUMBER        PATH '$.volumeTo')) t;
    END IF;
  END LOOP;

  :status_code := 201;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"rateCardNumber":"' || l_rc_num ||
        '","status":"' || l_status || '"}');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');

  DBMS_OUTPUT.PUT_LINE('POST /oc/ratecards/create handler updated (client_name removed).');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [2/2] PUT /oc/ratecards/:id -- run 20_oc_ratecard_update.sql
PROMPT ============================================================
PROMPT The PUT handler is fully defined in 20_oc_ratecard_update.sql.
PROMPT That file has already been updated to remove client_name.
PROMPT Please run 20_oc_ratecard_update.sql now to redeploy the PUT handler.
PROMPT

PROMPT >> 26b_fix_post_put_handlers.sql complete.
PROMPT >> After this, run 20_oc_ratecard_update.sql to fix the PUT handler.
