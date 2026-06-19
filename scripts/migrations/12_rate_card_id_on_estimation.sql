--==============================================================
-- migrations/12_rate_card_id_on_estimation.sql
-- O2C Platform — Wire rate_card_id through the estimation flow
--
-- Problem: OC_ESTIMATION.RATE_CARD_ID is always NULL because:
--   1. v_oc_rate_card_summary didn't expose opportunity_id, so the
--      frontend couldn't do a direct FK match.
--   2. The createEstimation ORDS handler didn't INSERT rate_card_id.
--
-- This migration fixes both gaps:
--   [1] Recreate v_oc_rate_card_summary with rc.opportunity_id
--   [2] Patch oc.ratecard/list handler: expose + filter by opportunity_id
--   [3] Patch oc.estimation/create handler: INSERT rate_card_id
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] Recreate v_oc_rate_card_summary — add opportunity_id
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_rate_card_summary AS
SELECT rc.rate_card_id,
       rc.rate_card_number,
       c.customer_name                                AS client_name,
       rc.opportunity_name,
       rc.opportunity_id,
       rc.currency_code,
       rc.contract_number,
       rc.status,
       rc.revenue_model,
       rc.version_no,
       rc.uom,
       rc.created_by,
       rc.created_on,
       rc.updated_on,
       rc.effective_start_date,
       rc.effective_end_date,
       (SELECT COUNT(*) FROM oc_rc_vol_line   WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_labor_line WHERE rate_card_id = rc.rate_card_id) +
       (SELECT COUNT(*) FROM oc_rc_milestone  WHERE rate_card_id = rc.rate_card_id)
         AS line_count
  FROM oc_rate_card rc
  LEFT JOIN oc_customer c ON c.customer_id = rc.client_id;
/

PROMPT v_oc_rate_card_summary recreated.

PROMPT ============================================================
PROMPT [2/3] Patch oc.ratecard/list handler — expose + filter by opportunity_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => 'list',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
      SELECT rate_card_id, rate_card_number, client_name,
             opportunity_name, opportunity_id,
             currency_code, contract_number,
             status, revenue_model, version_no,
             effective_start_date, effective_end_date,
             line_count, created_by, created_on
        FROM v_oc_rate_card_summary
       WHERE (:status         IS NULL OR status         = :status)
         AND (:client_name    IS NULL OR UPPER(client_name) LIKE '%' || UPPER(:client_name) || '%')
         AND (:revenue_model  IS NULL OR revenue_model  = :revenue_model)
         AND (:opportunity_id IS NULL OR opportunity_id = TO_NUMBER(:opportunity_id))
       ORDER BY created_on DESC
    ]'
  );
  COMMIT;
END;
/

PROMPT oc.ratecard/list handler patched.

PROMPT ============================================================
PROMPT [3/3] Patch oc.estimation create handler — INSERT rate_card_id
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => 'create',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body      CLOB    := :body_text;
  l_id        NUMBER;
  l_est_name  VARCHAR2(200);
  l_client_id NUMBER;
  l_model     VARCHAR2(50);
  l_cur_code  VARCHAR2(20);
BEGIN
  -- estimation_name: accept camelCase or snake_case, fallback to opportunity name
  l_est_name := NVL(
    JSON_VALUE(l_body,'$.estimationName'),
    NVL(JSON_VALUE(l_body,'$.estimation_name'),
        JSON_VALUE(l_body,'$.opportunity_name'))
  );

  -- client: accept clientId (numeric) or client_name (string lookup)
  l_client_id := TO_NUMBER(JSON_VALUE(l_body,'$.clientId'));
  IF l_client_id IS NULL THEN
    BEGIN
      SELECT customer_id INTO l_client_id
        FROM oc_customer
       WHERE UPPER(customer_name) = UPPER(JSON_VALUE(l_body,'$.client_name'))
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN l_client_id := NULL; END;
  END IF;

  -- model: accept model or revenue_model
  l_model := NVL(JSON_VALUE(l_body,'$.model'), JSON_VALUE(l_body,'$.revenue_model'));

  -- currency: accept currencyCode or currency_code
  l_cur_code := NVL(JSON_VALUE(l_body,'$.currencyCode'), JSON_VALUE(l_body,'$.currency_code'));

  INSERT INTO oc_estimation (
    estimation_name, client_id, opportunity_name, opportunity_id,
    contract_number, model, currency_code, rate_card_id,
    start_date, end_date, transition_end_date, created_by
  ) VALUES (
    l_est_name,
    l_client_id,
    NVL(JSON_VALUE(l_body,'$.opportunityName'),  JSON_VALUE(l_body,'$.opportunity_name')),
    NVL(JSON_VALUE(l_body,'$.opportunityId'),    JSON_VALUE(l_body,'$.opportunity_id')),
    NVL(JSON_VALUE(l_body,'$.contractNumber'),   JSON_VALUE(l_body,'$.contract_number')),
    l_model,
    l_cur_code,
    TO_NUMBER(JSON_VALUE(l_body,'$.rateCardId')),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.startDate'),   JSON_VALUE(l_body,'$.start_date')),   'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.endDate'),     JSON_VALUE(l_body,'$.end_date')),     'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.transitionEndDate'), JSON_VALUE(l_body,'$.transition_end_date')), 'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.createdBy'), JSON_VALUE(l_body,'$.created_by'))
  ) RETURNING estimation_id INTO l_id;

  COMMIT;

  HTP.P('{"estimation_id":' || l_id || '}');
END;
~'
  );
  COMMIT;
END;
/

PROMPT oc.estimation create handler patched.
PROMPT >> migrations/12_rate_card_id_on_estimation.sql complete.
