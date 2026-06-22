--==============================================================
-- migrations/22_fix_rate_card_linkage.sql
-- O2C Platform — Fix rate_card_id linkage between estimations,
--                rate cards, and the opportunities master
--
-- Problems fixed:
--   A) saveRateCardChain.js had a JSON.parse bug: oppCreate.body was
--      a raw string so oppBody.opportunityId was always undefined →
--      all rate cards saved with opportunity_id = NULL in oc_rate_card.
--
--   B) createEstimationChain.js had the same JSON.parse bug for the
--      inline opportunity-create path; also the createEstimation ORDS
--      handler did not read rate_card_id from oc_opportunities_master.
--
--   C) lovOpportunities GET handler was missing rate_card_id in its
--      SELECT → onClientSelectedChain.js could not read the canonical
--      rate_card_id from LOV data.
--
-- Steps:
--   1. Backfill oc_rate_card.opportunity_id (NULL rows) from
--      oc_opportunities_master where opportunity_name + client_id match.
--   2. Backfill oc_estimation.rate_card_id (NULL rows) from
--      oc_opportunities_master via opportunity_id FK.
--   3. Redeploy lovOpportunities GET handler — adds rate_card_id.
--   4. Redeploy createEstimation POST handler — reads rate_card_id
--      from oc_opportunities_master via subquery.
--
-- Idempotent.  Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Step 1 — Backfill oc_rate_card.opportunity_id where NULL
PROMPT ============================================================
DECLARE
  l_count NUMBER := 0;
BEGIN
  UPDATE oc_rate_card rc
     SET rc.opportunity_id = (
           SELECT om.opportunity_id
             FROM oc_opportunities_master om
            WHERE UPPER(om.opportunity_name) = UPPER(rc.opportunity_name)
              AND om.client_id = rc.client_id
              AND ROWNUM = 1
         )
   WHERE rc.opportunity_id IS NULL
     AND rc.opportunity_name IS NOT NULL;
  l_count := SQL%ROWCOUNT;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Backfilled ' || l_count || ' rate card(s) with opportunity_id.');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Step 1 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Step 2 — Backfill oc_estimation.rate_card_id where NULL
PROMPT ============================================================
DECLARE
  l_count NUMBER := 0;
BEGIN
  UPDATE oc_estimation e
     SET e.rate_card_id = (
           SELECT om.rate_card_id
             FROM oc_opportunities_master om
            WHERE om.opportunity_id = e.opportunity_id
              AND ROWNUM = 1
         )
   WHERE e.rate_card_id IS NULL
     AND e.opportunity_id IS NOT NULL;
  l_count := SQL%ROWCOUNT;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Backfilled ' || l_count || ' estimation(s) with rate_card_id.');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Step 2 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Step 3 — Redeploy lovOpportunities GET (add rate_card_id)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov',
    p_pattern     => 'opportunities',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => q'[
      SELECT o.opportunity_id,
             o.opportunity_name,
             o.client_id,
             c.customer_name AS client_name,
             o.status,
             o.rate_card_id
        FROM oc_opportunities_master o
        JOIN oc_customer c ON c.customer_id = o.client_id
       WHERE o.status NOT IN ('Cancelled', 'Lost')
       ORDER BY UPPER(o.opportunity_name)
    ]'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('lovOpportunities redeployed with rate_card_id.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Step 3 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Step 4 — Redeploy createEstimation POST handler
PROMPT         (reads rate_card_id from oc_opportunities_master)
PROMPT ============================================================
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => 'create',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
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
    (SELECT om.rate_card_id
       FROM oc_opportunities_master om
      WHERE om.opportunity_id = TO_NUMBER(NVL(JSON_VALUE(l_body,'$.opportunityId'),
                                              JSON_VALUE(l_body,'$.opportunity_id')))
        AND ROWNUM = 1),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.startDate'),   JSON_VALUE(l_body,'$.start_date')),   'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.endDate'),     JSON_VALUE(l_body,'$.end_date')),     'YYYY-MM-DD'),
    TO_DATE(NVL(JSON_VALUE(l_body,'$.transitionEndDate'), JSON_VALUE(l_body,'$.transition_end_date')), 'YYYY-MM-DD'),
    NVL(JSON_VALUE(l_body,'$.createdBy'), JSON_VALUE(l_body,'$.created_by'))
  ) RETURNING estimation_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"estimationId":' || l_id || ',"status":"Draft","versionNo":"V0.001"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('createEstimation handler redeployed.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Step 4 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Verify — current linkage state
PROMPT ============================================================
SELECT 'RC without opportunity_id' AS check_name, COUNT(*) AS cnt
  FROM oc_rate_card
 WHERE opportunity_id IS NULL
   AND opportunity_name IS NOT NULL
UNION ALL
SELECT 'EST without rate_card_id', COUNT(*)
  FROM oc_estimation
 WHERE rate_card_id IS NULL
   AND opportunity_id IS NOT NULL
UNION ALL
SELECT 'OPP_MASTER without rate_card_id', COUNT(*)
  FROM oc_opportunities_master
 WHERE rate_card_id IS NULL
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 22 complete.
PROMPT  Run the verify query above to confirm zero broken links.
PROMPT ============================================================
