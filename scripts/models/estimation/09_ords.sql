--==============================================================
-- models/estimation/09_ords.sql
-- O2C Platform — Estimation ORDS Module (oc.estimation)
--
-- Base path: /oc/estimations/
-- Endpoints (lifecycle):
--   GET   list                  → filterable estimation list
--   GET   :id                   → header + P&L totals
--   POST  create                → new Draft estimation
--   POST  :id/update            → update header fields
--   POST  :id/save              → recompute P&L (pkg_oc_estimation.save_estimation)
--   POST  :id/submit            → Draft → PendingL1
--   POST  :id/approve           → L1 or L2 approval (body: {"level":1|2})
--   POST  :id/reject            → any pending → Rejected
--   POST  :id/cancel            → any active → Cancelled
--   POST  :id/copy              → clone to new Draft version
--   GET   :id/history           → version snapshots
--   GET   :id/pnl               → monthly P&L snapshot rows
--
-- Resource Loading Sheet:
--   GET   :id/rls               → all active RLS lines
--   POST  :id/rls/upsert        → create/update RLS lines (JSON array)
--   DELETE :id/rls/:line_id     → soft-delete a line (is_active='N')
--   GET   :id/rls/:line_id/monthly  → monthly headcount rows
--   POST  :id/rls/:line_id/monthly/save → save monthly headcount (JSON array)
--
-- Other Cost / Revenue:
--   GET   :id/other-costs       → all active Other Cost lines
--   POST  :id/other-costs/upsert → create/update (JSON array)
--   DELETE :id/other-costs/:cost_id → soft-delete
--   GET   :id/other-costs/:cost_id/monthly → monthly amounts
--   POST  :id/other-costs/:cost_id/monthly/save → save monthly amounts
--
-- Volume Lines (Volume model):
--   GET   :id/vol-lines         → all active volume lines
--   POST  :id/vol-lines/upsert  → create/update (JSON array)
--   DELETE :id/vol-lines/:line_id → soft-delete
--   GET   :id/vol-lines/:line_id/monthly → monthly estimates
--   POST  :id/vol-lines/:line_id/monthly/save → save monthly volumes
--
-- General Inputs:
--   GET   :id/general-inputs    → GI % rows + country COLA table
--   POST  :id/general-inputs/save → save GI % rows (JSON array, year 0-7)
--   POST  :id/general-inputs/countries/save → save country COLA (JSON array)
--
-- Revenue Adjustment:
--   GET   :id/adjust-revenue    → current adjustment
--   POST  :id/adjust-revenue/save → upsert adjustment
--
-- Corporate Role / Rate LOVs (for RLS dropdowns):
--   GET   corp-roles            → OC_CORP_ROLE_MASTER list
--   GET   corp-rates            → OC_CORP_RATE_MASTER filtered by role/country
--
-- Full rebuild (DELETE_MODULE first).
-- Depends on: all estimation DDL, 08_pkg_estimation.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.estimation'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.estimation',
    p_base_path      => '/oc/estimations/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'O2C Revenue Estimation module.'
  );
  COMMIT;
END;
/


-- ================================================================
-- LIST  GET /oc/estimations/list
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => 'list');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => 'list', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT e.estimation_id,
             e.estimation_number,
             e.estimation_name,
             c.customer_name                         AS client_name,
             e.opportunity_name,
             e.model                                 AS revenue_model,
             e.contract_number,
             e.project_id,
             e.currency_code,
             e.status,
             e.version_no,
             e.is_latest,
             TO_CHAR(e.start_date, 'YYYY-MM-DD')     AS start_date,
             TO_CHAR(e.end_date,   'YYYY-MM-DD')     AS end_date,
             e.created_by,
             TO_CHAR(e.created_on, 'YYYY-MM-DD')     AS created_on,
             NVL(p.total_net_rev, 0)                 AS total_net_revenue,
             NVL(p.total_oper_margin, 0)             AS total_operating_margin
        FROM oc_estimation e
        JOIN oc_customer   c ON e.client_id = c.customer_id
        LEFT JOIN (
          SELECT estimation_id,
                 SUM(net_revenue)       AS total_net_rev,
                 SUM(operating_margin)  AS total_oper_margin
            FROM oc_est_pnl_monthly
           GROUP BY estimation_id
        ) p ON p.estimation_id = e.estimation_id
       WHERE (:status IS NULL OR e.status = :status)
         AND (:model  IS NULL OR e.model  = :model)
         AND (:client_name IS NULL OR UPPER(c.customer_name) LIKE '%' || UPPER(:client_name) || '%')
         AND (:is_latest IS NULL OR e.is_latest = :is_latest)
       ORDER BY e.created_on DESC
    ]');
  COMMIT;
END;
/


-- ================================================================
-- DETAIL  GET /oc/estimations/:id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  v_hdr  oc_estimation%ROWTYPE;
  v_ccy  VARCHAR2(10);
  v_cli  VARCHAR2(200);
  v_rc   VARCHAR2(40);
  v_totals SYS_REFCURSOR;
  v_tnet    NUMBER; v_tgross NUMBER; v_toper NUMBER;
  v_tdir    NUMBER; v_tgm    NUMBER; v_tcost  NUMBER; v_tgmpct NUMBER;
  v_json VARCHAR2(32767);
BEGIN
  SELECT * INTO v_hdr FROM oc_estimation WHERE estimation_id = :id;
  SELECT customer_name INTO v_cli FROM oc_customer WHERE customer_id = v_hdr.client_id;
  BEGIN
    SELECT rate_card_number INTO v_rc FROM oc_rate_card WHERE rate_card_id = v_hdr.rate_card_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN v_rc := NULL; END;

  SELECT NVL(SUM(gross_revenue),0), NVL(SUM(net_revenue),0),
         NVL(SUM(operating_margin),0), NVL(SUM(total_direct_cost),0),
         NVL(SUM(gross_margin),0),    NVL(SUM(total_cost),0)
    INTO v_tgross, v_tnet, v_toper, v_tdir, v_tgm, v_tcost
    FROM oc_est_pnl_monthly WHERE estimation_id = :id;
  v_tgmpct := CASE WHEN v_tgross > 0 THEN ROUND(v_tgm / v_tgross * 100, 2) ELSE 0 END;

  v_json :=
    '{"estimationId":' || v_hdr.estimation_id ||
    ',"estimationNumber":"' || NVL(v_hdr.estimation_number,'') || '"' ||
    ',"estimationName":"' || REPLACE(v_hdr.estimation_name,'"','\"') || '"' ||
    ',"clientId":' || v_hdr.client_id ||
    ',"clientName":"' || REPLACE(v_cli,'"','\"') || '"' ||
    ',"opportunityName":"' || REPLACE(v_hdr.opportunity_name,'"','\"') || '"' ||
    ',"opportunityId":' || NVL(TO_CHAR(v_hdr.opportunity_id),'null') ||
    ',"contractNumber":"' || NVL(v_hdr.contract_number,'') || '"' ||
    ',"model":"' || v_hdr.model || '"' ||
    ',"currencyCode":"' || v_hdr.currency_code || '"' ||
    ',"rateCardId":' || NVL(TO_CHAR(v_hdr.rate_card_id),'null') ||
    ',"rateCardNumber":"' || NVL(v_rc,'') || '"' ||
    ',"startDate":"' || TO_CHAR(v_hdr.start_date,'YYYY-MM-DD') || '"' ||
    ',"endDate":"' || TO_CHAR(v_hdr.end_date,'YYYY-MM-DD') || '"' ||
    ',"transitionEndDate":' || CASE WHEN v_hdr.transition_end_date IS NULL THEN 'null'
       ELSE '"' || TO_CHAR(v_hdr.transition_end_date,'YYYY-MM-DD') || '"' END ||
    ',"versionNo":"' || v_hdr.version_no || '"' ||
    ',"isLatest":"' || v_hdr.is_latest || '"' ||
    ',"parentEstimationId":' || NVL(TO_CHAR(v_hdr.parent_estimation_id),'null') ||
    ',"status":"' || v_hdr.status || '"' ||
    ',"submittedBy":"' || NVL(v_hdr.submitted_by,'') || '"' ||
    ',"l1ApprovedBy":"' || NVL(v_hdr.l1_approved_by,'') || '"' ||
    ',"l2ApprovedBy":"' || NVL(v_hdr.l2_approved_by,'') || '"' ||
    ',"notes":"' || REPLACE(NVL(v_hdr.notes,''),'"','\"') || '"' ||
    ',"createdBy":"' || v_hdr.created_by || '"' ||
    ',"createdOn":"' || TO_CHAR(v_hdr.created_on,'YYYY-MM-DD') || '"' ||
    ',"pnlTotals":{"grossRevenue":' || v_tgross ||
      ',"netRevenue":' || v_tnet ||
      ',"totalDirectCost":' || v_tdir ||
      ',"totalCost":' || v_tcost ||
      ',"grossMargin":' || v_tgm ||
      ',"grossMarginPct":' || v_tgmpct ||
      ',"operatingMargin":' || v_toper || '}' ||
    '}';
  HTP.P(v_json);
EXCEPTION
  WHEN NO_DATA_FOUND THEN :status_code := 404; HTP.P('{"error":"Estimation not found"}');
  WHEN OTHERS THEN :status_code := 500;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- CREATE  POST /oc/estimations/create
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => 'create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => 'create', p_method => 'POST',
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
    NVL(
      TO_NUMBER(NVL(JSON_VALUE(l_body,'$.rateCardId'), JSON_VALUE(l_body,'$.rate_card_id'))),
      (SELECT om.rate_card_id
         FROM oc_opportunities_master om
        WHERE om.opportunity_id = TO_NUMBER(NVL(JSON_VALUE(l_body,'$.opportunityId'),
                                                JSON_VALUE(l_body,'$.opportunity_id')))
          AND ROWNUM = 1)
    ),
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
    ~');
  COMMIT;
END;
/


-- ================================================================
-- UPDATE  POST /oc/estimations/:id/update
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/update');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/update', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body   CLOB := :body_text;
  l_latest oc_estimation.is_latest%TYPE;
  l_status oc_estimation.status%TYPE;
BEGIN
  -- Guard: superseded versions are locked; approved/rejected/cancelled are not editable.
  SELECT is_latest, status INTO l_latest, l_status
    FROM oc_estimation WHERE estimation_id = :id;
  IF l_latest = 'N' THEN
    :status_code := 409;
    HTP.P('{"error":"This is a superseded version — locked. Edit the latest version instead."}');
    RETURN;
  END IF;
  IF l_status NOT IN ('Draft','PendingL1','PendingL2') THEN
    :status_code := 409;
    HTP.P('{"error":"Estimation is ' || l_status || ' — cannot modify."}');
    RETURN;
  END IF;

  UPDATE oc_estimation
     SET estimation_name    = NVL(JSON_VALUE(l_body,'$.estimationName'),  estimation_name),
         opportunity_name   = NVL(JSON_VALUE(l_body,'$.opportunityName'), opportunity_name),
         opportunity_id     = NVL(JSON_VALUE(l_body,'$.opportunityId'),   opportunity_id),
         contract_number    = NVL(JSON_VALUE(l_body,'$.contractNumber'),  contract_number),
         currency_code      = NVL(JSON_VALUE(l_body,'$.currencyCode'),    currency_code),
         rate_card_id       = NVL(TO_NUMBER(JSON_VALUE(l_body,'$.rateCardId')), rate_card_id),
         start_date         = NVL(TO_DATE(JSON_VALUE(l_body,'$.startDate'),'YYYY-MM-DD'),  start_date),
         end_date           = NVL(TO_DATE(JSON_VALUE(l_body,'$.endDate'),  'YYYY-MM-DD'),  end_date),
         transition_end_date= NVL(TO_DATE(JSON_VALUE(l_body,'$.transitionEndDate'),'YYYY-MM-DD'),
                                  transition_end_date),
         notes              = NVL(JSON_VALUE(l_body,'$.notes'), notes),
         updated_by         = JSON_VALUE(l_body,'$.updatedBy'),
         updated_on         = SYSTIMESTAMP
   WHERE estimation_id = :id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Estimation not found"}');
  ELSE COMMIT; HTP.P('{"status":"updated"}'); END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    :status_code := 404; HTP.P('{"error":"Estimation not found"}');
  WHEN OTHERS THEN
    ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- SAVE  POST /oc/estimations/:id/save
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_user VARCHAR2(100) := JSON_VALUE(:body_text,'$.user');
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  pkg_oc_estimation.save_estimation(:id, NVL(l_user,'system'));
  HTP.P('{"status":"saved","estimationId":' || :id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- SUBMIT  POST /oc/estimations/:id/submit
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/submit');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/submit', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_user VARCHAR2(100) := JSON_VALUE(:body_text,'$.user');
BEGIN
  pkg_oc_estimation.submit_estimation(:id, NVL(l_user,'system'));
  HTP.P('{"status":"PendingL1"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- APPROVE  POST /oc/estimations/:id/approve
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/approve');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/approve', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB   := :body_text;
  l_user  VARCHAR2(100) := JSON_VALUE(l_body,'$.user');
  l_level NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.level')), 1);
  l_note  VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
BEGIN
  pkg_oc_estimation.approve_estimation(:id, NVL(l_user,'system'), l_level, l_note);
  HTP.P('{"status":"' || CASE WHEN l_level=1 THEN 'PendingL2' ELSE 'Approved' END || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- REJECT  POST /oc/estimations/:id/reject
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/reject');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/reject', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
BEGIN
  pkg_oc_estimation.reject_estimation(
    :id,
    NVL(JSON_VALUE(l_body,'$.user'),'system'),
    NVL(JSON_VALUE(l_body,'$.reason'),'No reason provided')
  );
  HTP.P('{"status":"Rejected"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- CANCEL  POST /oc/estimations/:id/cancel
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/cancel');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/cancel', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
BEGIN
  pkg_oc_estimation.cancel_estimation(
    :id,
    NVL(JSON_VALUE(l_body,'$.user'),'system'),
    JSON_VALUE(l_body,'$.reason')
  );
  HTP.P('{"status":"Cancelled"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- COPY  POST /oc/estimations/:id/copy
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/copy');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/copy', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  -- Bind :body_text to a local CLOB once; referencing the stream bind more than
  -- once in the same statement raises ORA-17270 (duplicate stream parameter).
  l_body   CLOB          := :body_text;
  l_user   VARCHAR2(100) := JSON_VALUE(l_body,'$.user');
  l_model  VARCHAR2(30)  := JSON_VALUE(l_body,'$.newModel');
  l_new_id NUMBER;
BEGIN
  l_new_id := pkg_oc_estimation.copy_estimation(:id, NVL(l_user,'system'), l_model);
  :status_code := 201;
  HTP.P('{"newEstimationId":' || l_new_id || ',"status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- HISTORY  GET /oc/estimations/:id/history
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/history');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/history', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT history_id, estimation_id, version_no,
             created_by, TO_CHAR(created_on,'YYYY-MM-DD HH24:MI:SS') AS created_on,
             snapshot_json
        FROM oc_estimation_history
       WHERE estimation_id = :id
       ORDER BY history_id DESC
    ]');
  COMMIT;
END;
/


-- ================================================================
-- VERSIONS  GET /oc/estimations/:id/versions
--   All version rows that share this estimation's number (the full
--   version chain V0.001, V0.002, …). Feeds the Version History dialog.
--   Ordered oldest → newest by row id (creation order).
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/versions');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/versions', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT e.estimation_id,
             e.estimation_number,
             e.version_no,
             e.is_latest,
             e.status,
             e.created_by,
             TO_CHAR(e.created_on,   'YYYY-MM-DD HH24:MI') AS created_on,
             e.l2_approved_by,
             TO_CHAR(e.l2_approved_on,'YYYY-MM-DD HH24:MI') AS l2_approved_on
        FROM oc_estimation e
       WHERE e.estimation_number = (
               SELECT estimation_number FROM oc_estimation WHERE estimation_id = :id)
       ORDER BY e.estimation_id
    ]');
  COMMIT;
END;
/


-- ================================================================
-- P&L  GET /oc/estimations/:id/pnl
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/pnl');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/pnl', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT pnl_id, estimation_id, period_year, period_month, month_index,
             headcount_total, billed_hrs, working_hrs,
             labor_revenue, volume_revenue, fixed_revenue, other_revenue_total,
             gross_revenue, discount, net_revenue,
             resource_cost, other_direct_labor, other_direct_non_labor, total_direct_cost,
             direct_gm, travel_cost, contingency_cost, commission_cost,
             innovation_cost, mgmt_overhead, gross_margin,
             sga_cost, total_cost, operating_margin,
             computed_by, TO_CHAR(computed_on,'YYYY-MM-DD HH24:MI:SS') AS computed_on
        FROM oc_est_pnl_monthly
       WHERE estimation_id = :id
       ORDER BY period_year, period_month
    ]');
  COMMIT;
END;
/


-- ================================================================
-- RLS LINES  GET /oc/estimations/:id/rls
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/rls');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/rls', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT r.line_id, r.estimation_id, r.line_no,
             r.role_id, r.role_name, r.grade, cr.role_code,
             r.description, r.client_role_id, r.resource_type,
             r.client_interview, r.billing_status,
             r.country_id, oc.country_name, r.city,
             r.resource_count,
             r.allocation_pct, r.billable_hrs_per_day, r.utilization_pct,
             COALESCE(
               ll.bill_rate_per_hour,
               (SELECT lbl.bill_rate_per_hour
                  FROM oc_rc_labor_line lbl
                 WHERE lbl.rate_card_id       = (SELECT rate_card_id FROM oc_estimation WHERE estimation_id = r.estimation_id)
                   AND UPPER(lbl.role_name)   = (SELECT UPPER(crm.role_name) FROM oc_corp_role_master crm WHERE crm.role_id = r.client_role_id AND ROWNUM = 1)
                   AND UPPER(lbl.country)     = UPPER(oc.country_name)
                   AND lbl.bill_rate_per_hour > 0
                   AND ROWNUM = 1),
               r.bill_rate_per_hr
             ) AS bill_rate_per_hr,
             r.corp_rate_per_hr,
             r.cost_rate_per_hr, r.contractor_cost_per_hr,
             TO_CHAR(r.eff_start_date,      'YYYY-MM-DD') AS eff_start_date,
             TO_CHAR(r.transition_end_date, 'YYYY-MM-DD') AS transition_end_date,
             TO_CHAR(r.eff_end_date,        'YYYY-MM-DD') AS eff_end_date,
             r.rc_labor_line_id,
             TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD') AS rc_line_effective_start,
             TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD') AS rc_line_effective_end,
             ll.uom,
             ll.uom_bill_rate,
             r.is_active
        FROM oc_est_rls_line    r
        LEFT JOIN oc_corp_role_master cr ON r.role_id         = cr.role_id
        LEFT JOIN oc_country          oc ON r.country_id      = oc.country_id
        LEFT JOIN oc_rc_labor_line    ll ON r.rc_labor_line_id = ll.line_id
       WHERE r.estimation_id = :id AND r.is_active = 'Y'
       ORDER BY r.line_no
    ]');
  COMMIT;
END;
/


-- ================================================================
-- RLS UPSERT  POST /oc/estimations/:id/rls/upsert
-- Body: {"user":"...", "lines":[{lineNo, roleId, roleName, grade,
--   clientRoleId, resourceType, billingStatus, countryId,
--   resourceCount, allocationPct, billableHrsPerDay, utilizationPct,
--   billRatePerHr, corpRatePerHr, costRatePerHr, contractorCostPerHr,
--   effStartDate, transitionEndDate, effEndDate,
--   rcLaborLineId},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/rls/upsert');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/rls/upsert', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB         := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_next_no NUMBER;
  l_cnt     NUMBER        := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_id                NUMBER        PATH '$.lineId',
        line_no                NUMBER        PATH '$.lineNo',
        role_id                NUMBER        PATH '$.roleId',
        role_name              VARCHAR2(200) PATH '$.roleName',
        grade                  VARCHAR2(50)  PATH '$.grade',
        description            VARCHAR2(500) PATH '$.description',
        client_role_id         NUMBER        PATH '$.clientRoleId',
        resource_type          VARCHAR2(20)  PATH '$.resourceType',
        client_interview       VARCHAR2(1)   PATH '$.clientInterview',
        billing_status         VARCHAR2(20)  PATH '$.billingStatus',
        country_id             NUMBER        PATH '$.countryId',
        city                   VARCHAR2(100) PATH '$.city',
        resource_count         NUMBER        PATH '$.resourceCount',
        allocation_pct         NUMBER        PATH '$.allocationPct',
        billable_hrs_per_day   NUMBER        PATH '$.billableHrsPerDay',
        utilization_pct        NUMBER        PATH '$.utilizationPct',
        bill_rate_per_hr       NUMBER        PATH '$.billRatePerHr',
        corp_rate_per_hr       NUMBER        PATH '$.corpRatePerHr',
        cost_rate_per_hr       NUMBER        PATH '$.costRatePerHr',
        contractor_cost_per_hr NUMBER        PATH '$.contractorCostPerHr',
        eff_start_date         VARCHAR2(10)  PATH '$.effStartDate',
        transition_end_date    VARCHAR2(10)  PATH '$.transitionEndDate',
        eff_end_date           VARCHAR2(10)  PATH '$.effEndDate',
        rc_labor_line_id       NUMBER        PATH '$.rcLaborLineId'
      )) jt
  ) LOOP
    /* Resolve line_no: prefer line_id lookup (PK) over client-sent line_no */
    IF rec.line_id IS NOT NULL THEN
      BEGIN
        SELECT line_no INTO l_next_no
          FROM oc_est_rls_line
         WHERE line_id = rec.line_id AND estimation_id = :id;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_next_no := NULL;
      END;
    END IF;
    IF l_next_no IS NULL THEN
      IF rec.line_no IS NULL THEN
        SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
          FROM oc_est_rls_line WHERE estimation_id = :id;
      ELSE
        l_next_no := rec.line_no;
      END IF;
    END IF;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS estimation_id, l_next_no AS line_no FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      role_id                = NVL(rec.role_id,              dest.role_id),
      role_name              = NVL(rec.role_name,            dest.role_name),
      grade                  = NVL(rec.grade,                dest.grade),
      description            = rec.description,
      client_role_id         = rec.client_role_id,
      resource_type          = NVL(rec.resource_type,        dest.resource_type),
      client_interview       = NVL(rec.client_interview,     dest.client_interview),
      billing_status         = NVL(rec.billing_status,       dest.billing_status),
      country_id             = NVL(rec.country_id,           dest.country_id),
      city                   = rec.city,
      resource_count         = NVL(rec.resource_count,       dest.resource_count),
      allocation_pct         = NVL(rec.allocation_pct,       dest.allocation_pct),
      billable_hrs_per_day   = NVL(rec.billable_hrs_per_day, dest.billable_hrs_per_day),
      utilization_pct        = NVL(rec.utilization_pct,      dest.utilization_pct),
      bill_rate_per_hr       = NVL(rec.bill_rate_per_hr,     dest.bill_rate_per_hr),
      corp_rate_per_hr       = NVL(rec.corp_rate_per_hr,     dest.corp_rate_per_hr),
      cost_rate_per_hr       = NVL(rec.cost_rate_per_hr,     dest.cost_rate_per_hr),
      contractor_cost_per_hr = NVL(rec.contractor_cost_per_hr, dest.contractor_cost_per_hr),
      eff_start_date         = NVL(TO_DATE(rec.eff_start_date,'YYYY-MM-DD'), dest.eff_start_date),
      transition_end_date    = TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      eff_end_date           = TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rc_labor_line_id       = NVL(rec.rc_labor_line_id, dest.rc_labor_line_id),
      is_active  = 'Y',
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade, description,
      client_role_id, resource_type, client_interview, billing_status,
      country_id, city,
      resource_count, allocation_pct, billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr, cost_rate_per_hr, contractor_cost_per_hr,
      eff_start_date, transition_end_date, eff_end_date,
      rc_labor_line_id, created_by
    ) VALUES (
      :id, l_next_no, rec.role_id,
      NVL(rec.role_name, (SELECT role_name FROM oc_corp_role_master WHERE role_id = rec.role_id)),
      NVL(rec.grade,     (SELECT grade     FROM oc_corp_role_master WHERE role_id = rec.role_id)),
      rec.description, rec.client_role_id,
      rec.resource_type, NVL(rec.client_interview,'N'), rec.billing_status,
      rec.country_id, rec.city,
      NVL(rec.resource_count,1), NVL(rec.allocation_pct,100),
      NVL(rec.billable_hrs_per_day,8), NVL(rec.utilization_pct,100),
      rec.bill_rate_per_hr, rec.corp_rate_per_hr, rec.cost_rate_per_hr, rec.contractor_cost_per_hr,
      TO_DATE(rec.eff_start_date,'YYYY-MM-DD'),
      TO_DATE(rec.transition_end_date,'YYYY-MM-DD'),
      TO_DATE(rec.eff_end_date,'YYYY-MM-DD'),
      rec.rc_labor_line_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT;
  :status_code := 201;
  HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- RLS DELETE  DELETE /oc/estimations/:id/rls/:line_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/rls/:line_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/rls/:line_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  UPDATE oc_est_rls_line SET is_active='N', updated_on=SYSTIMESTAMP
   WHERE line_id=:line_id AND estimation_id=:id;
  IF SQL%ROWCOUNT=0 THEN :status_code:=404; HTP.P('{"error":"RLS line not found"}');
  ELSE COMMIT; HTP.P('{"status":"deleted"}'); END IF;
EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code:=400;
  HTP.P('{"error":"'||REPLACE(SQLERRM,'"','\"')||'"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- RLS MONTHLY  GET /oc/estimations/:id/rls/:line_id/monthly
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rls/:line_id/monthly');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern => ':id/rls/:line_id/monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT monthly_id, line_id, period_year, period_month, month_index,
             headcount, is_override
        FROM oc_est_rls_monthly
       WHERE line_id = :line_id
       ORDER BY period_year, period_month
    ]');
  COMMIT;
END;
/


-- ================================================================
-- RLS MONTHLY SAVE  POST /oc/estimations/:id/rls/:line_id/monthly/save
-- Body: {"user":"...", "months":[{periodYear, periodMonth, monthIndex,
--         headcount, isOverride},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rls/:line_id/monthly/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/:line_id/monthly/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        period_year  NUMBER       PATH '$.periodYear',
        period_month NUMBER       PATH '$.periodMonth',
        month_index  NUMBER       PATH '$.monthIndex',
        headcount    NUMBER       PATH '$.headcount',
        is_override  VARCHAR2(1)  PATH '$.isOverride'
      )) jt
  ) LOOP
    MERGE INTO oc_est_rls_monthly dest
    USING (SELECT :line_id AS line_id, rec.period_year AS py, rec.period_month AS pm FROM DUAL) src
    ON (dest.line_id = src.line_id AND dest.period_year = src.py AND dest.period_month = src.pm)
    WHEN MATCHED THEN UPDATE SET
      headcount   = NVL(rec.headcount,   dest.headcount),
      is_override = NVL(rec.is_override, dest.is_override),
      updated_by  = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      line_id, period_year, period_month, month_index, headcount, is_override, created_by
    ) VALUES (
      :line_id, rec.period_year, rec.period_month, NVL(rec.month_index,1),
      NVL(rec.headcount,0), NVL(rec.is_override,'N'), l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT;
  :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS  GET /oc/estimations/:id/other-costs
-- Returns: [{ocr_id, category, cost_type, vendor_name, description,
--            total_amount, monthly_amounts:{label:amount,...}}]
-- ================================================================
BEGIN
  -- DEFINE_TEMPLATE/DEFINE_HANDLER are idempotent: re-running updates the
  -- existing template and handler in place (ORDS exposes no per-template delete).
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/other-costs');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  CURSOR c_lines IS
    SELECT o.cost_id,
           NVL(o.category,    '') AS category,
           NVL(ct.type_name,  '') AS cost_type,
           NVL(o.vendor_name, '') AS vendor_name,
           NVL(o.description, '') AS description,
           NVL((SELECT SUM(m.amount) FROM oc_est_other_cost_monthly m
                 WHERE m.cost_id = o.cost_id), 0) AS total_amount
      FROM oc_est_other_cost o
      LEFT JOIN oc_est_cost_type ct ON o.cost_type_id = ct.cost_type_id
     WHERE o.estimation_id = :id AND o.is_active = 'Y'
     ORDER BY o.line_no;
  CURSOR c_monthly(p_id NUMBER) IS
    SELECT period_year, period_month, amount
      FROM oc_est_other_cost_monthly
     WHERE cost_id = p_id ORDER BY period_year, period_month;
  l_mon CONSTANT VARCHAR2(40) := 'JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC';
  l_json CLOB := '{"items":[';
  l_mth  CLOB;
  l_first  BOOLEAN := TRUE;
  l_mfirst BOOLEAN;
  l_lbl VARCHAR2(10);
BEGIN
  FOR r IN c_lines LOOP
    l_mth := '{'; l_mfirst := TRUE;
    FOR m IN c_monthly(r.cost_id) LOOP
      l_lbl := SUBSTR(l_mon,(m.period_month-1)*3+1,3)
               ||' '||LPAD(TO_CHAR(MOD(m.period_year,100)),2,'0');
      IF NOT l_mfirst THEN l_mth := l_mth||','; END IF;
      l_mth    := l_mth||'"'||l_lbl||'":'||TO_CHAR(NVL(m.amount,0));
      l_mfirst := FALSE;
    END LOOP;
    l_mth := l_mth||'}';
    IF NOT l_first THEN l_json := l_json||','; END IF;
    l_json := l_json
      ||'{"ocr_id":'       ||r.cost_id
      ||',"category":"'    ||REPLACE(r.category,   '"','\"')||'"'
      ||',"cost_type":"'   ||REPLACE(r.cost_type,  '"','\"')||'"'
      ||',"vendor_name":"' ||REPLACE(r.vendor_name,'"','\"')||'"'
      ||',"description":"' ||REPLACE(r.description,'"','\"')||'"'
      ||',"total_amount":' ||r.total_amount
      ||',"monthly_amounts":'||l_mth
      ||'}';
    l_first := FALSE;
  END LOOP;
  HTP.P(l_json||']}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS UPSERT  POST /oc/estimations/:id/other-costs/upsert
-- Body: {ocrId(null=INSERT), category, costType(name string),
--        vendorName, description, months:[{label:"MMM YY",amount}], user}
-- ================================================================
BEGIN
  -- DEFINE_TEMPLATE/DEFINE_HANDLER are idempotent (ORDS has no per-template delete).
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/upsert');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/other-costs/upsert',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body     CLOB          := :body_text;
  l_user     VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_ocr_id   NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.ocrId'));
  l_category VARCHAR2(50)  := JSON_VALUE(l_body,'$.category');
  l_ctype    VARCHAR2(100) := JSON_VALUE(l_body,'$.costType');
  l_vendor   VARCHAR2(200) := JSON_VALUE(l_body,'$.vendorName');
  l_desc     VARCHAR2(500) := JSON_VALUE(l_body,'$.description');
  l_type_id  NUMBER;
  l_line_no  NUMBER;
  l_cost_id  NUMBER;
  l_mon      CONSTANT VARCHAR2(40) := 'JANFEBMARAPRMAYJUNJULAUGSEPOCTNOVDEC';
  l_lbl3     VARCHAR2(3);
  l_year     NUMBER;
  l_month    NUMBER;
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  -- Resolve cost_type_id by name; auto-create entry if not seeded
  BEGIN
    SELECT cost_type_id INTO l_type_id FROM oc_est_cost_type
     WHERE category = l_category AND type_name = l_ctype AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    INSERT INTO oc_est_cost_type (category, type_name, status, created_by)
    VALUES (l_category, l_ctype, 'Active', l_user)
    RETURNING cost_type_id INTO l_type_id;
  END;

  IF l_ocr_id IS NULL THEN
    SELECT NVL(MAX(line_no), 0) + 1 INTO l_line_no
      FROM oc_est_other_cost WHERE estimation_id = :id;
    INSERT INTO oc_est_other_cost
      (estimation_id, line_no, category, cost_type_id, vendor_name, description, created_by)
    VALUES (:id, l_line_no, l_category, l_type_id, l_vendor, l_desc, l_user)
    RETURNING cost_id INTO l_cost_id;
  ELSE
    UPDATE oc_est_other_cost
       SET category     = l_category,
           cost_type_id = l_type_id,
           vendor_name  = l_vendor,
           description  = l_desc,
           updated_by   = l_user,
           updated_on   = SYSTIMESTAMP
     WHERE cost_id = l_ocr_id AND estimation_id = :id;
    l_cost_id := l_ocr_id;
  END IF;

  -- Save monthly amounts inline: months:[{label:"JAN 26", amount:500}]
  FOR m IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        label  VARCHAR2(10) PATH '$.label',
        amount NUMBER       PATH '$.amount',
        idx    FOR ORDINALITY
      )) jt
  ) LOOP
    BEGIN
      l_lbl3  := UPPER(SUBSTR(m.label, 1, 3));
      l_year  := 2000 + TO_NUMBER(TRIM(SUBSTR(m.label, 5, 2)));
      l_month := (INSTR(l_mon, l_lbl3) + 2) / 3;
      IF l_month BETWEEN 1 AND 12 AND l_year > 2000 THEN
        MERGE INTO oc_est_other_cost_monthly dest
        USING (SELECT l_cost_id AS cid, l_year AS py, l_month AS pm FROM DUAL) src
        ON (dest.cost_id = src.cid AND dest.period_year = src.py AND dest.period_month = src.pm)
        WHEN MATCHED THEN UPDATE SET
          amount = NVL(m.amount, 0), month_index = m.idx - 1,
          updated_by = l_user, updated_on = SYSTIMESTAMP
        WHEN NOT MATCHED THEN INSERT
          (cost_id, period_year, period_month, month_index, amount, created_by)
        VALUES (l_cost_id, l_year, l_month, m.idx - 1, NVL(m.amount, 0), l_user);
      END IF;
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"costId":' || l_cost_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS DELETE  DELETE /oc/estimations/:id/other-costs/:cost_id
-- Soft-deletes a cost line (sets is_active = 'N')
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/:cost_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/other-costs/:cost_id',
    p_method        => 'DELETE',
    p_source_type   => ORDS.source_type_plsql,
    p_source => q'~
DECLARE l_rows NUMBER;
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  UPDATE oc_est_other_cost
     SET is_active = 'N', updated_on = SYSTIMESTAMP
   WHERE cost_id = :cost_id AND estimation_id = :id;
  l_rows := SQL%ROWCOUNT;
  COMMIT;
  :status_code := 200;
  HTP.P('{"deleted":' || l_rows || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS MONTHLY  GET /oc/estimations/:id/other-costs/:cost_id/monthly
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/:cost_id/monthly');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/:cost_id/monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT monthly_id, cost_id, period_year, period_month, month_index, amount
        FROM oc_est_other_cost_monthly
       WHERE cost_id = :cost_id
       ORDER BY period_year, period_month
    ]');
  COMMIT;
END;
/


-- ================================================================
-- OTHER COSTS MONTHLY SAVE
--   POST /oc/estimations/:id/other-costs/:cost_id/monthly/save
-- Body: {"user":"...", "months":[{periodYear, periodMonth, monthIndex, amount},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/other-costs/:cost_id/monthly/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/other-costs/:cost_id/monthly/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        period_year  NUMBER PATH '$.periodYear',
        period_month NUMBER PATH '$.periodMonth',
        month_index  NUMBER PATH '$.monthIndex',
        amount       NUMBER PATH '$.amount'
      )) jt
  ) LOOP
    MERGE INTO oc_est_other_cost_monthly dest
    USING (SELECT :cost_id AS cost_id, rec.period_year AS py, rec.period_month AS pm FROM DUAL) src
    ON (dest.cost_id = src.cost_id AND dest.period_year = src.py AND dest.period_month = src.pm)
    WHEN MATCHED THEN UPDATE SET
      amount=NVL(rec.amount,0), updated_by=l_user, updated_on=SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT
      (cost_id, period_year, period_month, month_index, amount, created_by)
    VALUES (:cost_id, rec.period_year, rec.period_month,
            NVL(rec.month_index,1), NVL(rec.amount,0), l_user);
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- VOL LINES  GET /oc/estimations/:id/vol-lines
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT v.line_id, v.estimation_id, v.line_no,
             v.item_id, ci.item_name,
             v.unit_id, cu.unit_name,
             v.rate_card_line_id,
             v.monthly_estimated_volume,
             rcl.rate_type, rcl.baseline_volume, rcl.rate AS flat_rate,
             rcl.fixed_amount, rcl.deadband_applicable, rcl.deadband_type,
             v.is_active
        FROM oc_est_vol_line    v
        LEFT JOIN oc_catalogue_item ci  ON v.item_id          = ci.item_id
        LEFT JOIN oc_catalogue_unit cu  ON v.unit_id          = cu.unit_id
        LEFT JOIN oc_rc_vol_line    rcl ON v.rate_card_line_id = rcl.line_id
       WHERE v.estimation_id = :id AND v.is_active = 'Y'
       ORDER BY v.line_no
    ]');
  COMMIT;
END;
/


-- ================================================================
-- VOL LINES UPSERT  POST /oc/estimations/:id/vol-lines/upsert
-- Body: {"user":"...", "lines":[{lineNo, itemId, unitId, rateCardLineId},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/vol-lines/upsert');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-lines/upsert', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no           NUMBER PATH '$.lineNo',
        item_id           NUMBER PATH '$.itemId',
        unit_id           NUMBER PATH '$.unitId',
        rate_card_line_id NUMBER PATH '$.rateCardLineId',
        monthly_est_vol   NUMBER PATH '$.monthlyEstimatedVolume',
        has_mev           VARCHAR2(5) EXISTS PATH '$.monthlyEstimatedVolume'
      )) jt
  ) LOOP
    MERGE INTO oc_est_vol_line dest
    USING (SELECT :id AS estimation_id, rec.line_no AS ln FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.ln)
    WHEN MATCHED THEN UPDATE SET
      item_id           = NVL(rec.item_id,           dest.item_id),
      unit_id           = NVL(rec.unit_id,           dest.unit_id),
      rate_card_line_id = NVL(rec.rate_card_line_id, dest.rate_card_line_id),
      -- written only when the key is present: explicit null clears the value,
      -- payloads that omit monthlyEstimatedVolume leave the stored value untouched
      monthly_estimated_volume = CASE WHEN rec.has_mev = 'true'
                                      THEN rec.monthly_est_vol
                                      ELSE dest.monthly_estimated_volume END,
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, item_id, unit_id, rate_card_line_id,
      monthly_estimated_volume, created_by
    ) VALUES (
      :id, rec.line_no, rec.item_id, rec.unit_id, rec.rate_card_line_id,
      rec.monthly_est_vol, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- VOL MONTHLY  GET /oc/estimations/:id/vol-lines/:line_id/monthly
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/vol-lines/:line_id/monthly');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern => ':id/vol-lines/:line_id/monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT monthly_id, line_id, period_year, period_month, month_index,
             est_volume, est_revenue
        FROM oc_est_vol_monthly
       WHERE line_id = :line_id
       ORDER BY period_year, period_month
    ]');
  COMMIT;
END;
/


-- ================================================================
-- VOL MONTHLY SAVE
--   POST /oc/estimations/:id/vol-lines/:line_id/monthly/save
-- Body: {"user":"...", "months":[{periodYear, periodMonth, monthIndex, estVolume},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/vol-lines/:line_id/monthly/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-lines/:line_id/monthly/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        period_year  NUMBER PATH '$.periodYear',
        period_month NUMBER PATH '$.periodMonth',
        month_index  NUMBER PATH '$.monthIndex',
        est_volume   NUMBER PATH '$.estVolume'
      )) jt
  ) LOOP
    MERGE INTO oc_est_vol_monthly dest
    USING (SELECT :line_id AS line_id, rec.period_year AS py, rec.period_month AS pm FROM DUAL) src
    ON (dest.line_id = src.line_id AND dest.period_year = src.py AND dest.period_month = src.pm)
    WHEN MATCHED THEN UPDATE SET
      est_volume  = rec.est_volume,
      est_revenue = NULL,  -- will be recomputed on next save
      updated_by  = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      line_id, period_year, period_month, month_index, est_volume, created_by
    ) VALUES (:line_id, rec.period_year, rec.period_month,
              NVL(rec.month_index,1), rec.est_volume, l_user);
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- GENERAL INPUTS  GET /oc/estimations/:id/general-inputs
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/general-inputs');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/general-inputs', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT gi_id, estimation_id, year_index,
             travel_pct, contingency_pct, commissions_pct,
             innovation_fund_pct, mgmt_overheads_pct, sga_costs_pct
        FROM oc_est_general_input
       WHERE estimation_id = :id
       ORDER BY year_index
    ]');
  COMMIT;
END;
/


-- ================================================================
-- GENERAL INPUTS SAVE  POST /oc/estimations/:id/general-inputs/save
-- Body: {"user":"...", "rows":[{yearIndex, travelPct, contingencyPct,
--   commissionsPct, innovationFundPct, mgmtOverheadsPct, sgaCostsPct},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/general-inputs/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/general-inputs/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  pkg_oc_estimation.assert_editable(:id);
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.rows[*]' COLUMNS (
        year_index          NUMBER PATH '$.yearIndex',
        travel_pct          NUMBER PATH '$.travelPct',
        contingency_pct     NUMBER PATH '$.contingencyPct',
        commissions_pct     NUMBER PATH '$.commissionsPct',
        innovation_fund_pct NUMBER PATH '$.innovationFundPct',
        mgmt_overheads_pct  NUMBER PATH '$.mgmtOverheadsPct',
        sga_costs_pct       NUMBER PATH '$.sgaCostsPct'
      )) jt
  ) LOOP
    MERGE INTO oc_est_general_input dest
    USING (SELECT :id AS estimation_id, rec.year_index AS yi FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.year_index = src.yi)
    WHEN MATCHED THEN UPDATE SET
      travel_pct          = NVL(rec.travel_pct,          dest.travel_pct),
      contingency_pct     = NVL(rec.contingency_pct,     dest.contingency_pct),
      commissions_pct     = NVL(rec.commissions_pct,     dest.commissions_pct),
      innovation_fund_pct = NVL(rec.innovation_fund_pct, dest.innovation_fund_pct),
      mgmt_overheads_pct  = NVL(rec.mgmt_overheads_pct,  dest.mgmt_overheads_pct),
      sga_costs_pct       = NVL(rec.sga_costs_pct,       dest.sga_costs_pct),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, year_index, travel_pct, contingency_pct, commissions_pct,
      innovation_fund_pct, mgmt_overheads_pct, sga_costs_pct, created_by
    ) VALUES (
      :id, rec.year_index, NVL(rec.travel_pct,0), NVL(rec.contingency_pct,0),
      NVL(rec.commissions_pct,0), NVL(rec.innovation_fund_pct,0),
      NVL(rec.mgmt_overheads_pct,0), NVL(rec.sga_costs_pct,0), l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- COUNTRY COLA  GET /oc/estimations/:id/country-cola
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/country-cola');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/country-cola', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT gc.gi_country_id, gc.country_id, c.country_name,
             cc.cola_id, cc.year_index,
             cc.contractor_cola_pct, cc.annual_rate_discount_pct
        FROM oc_est_gi_country       gc
        JOIN oc_country              c  ON gc.country_id    = c.country_id
        JOIN oc_est_gi_country_cola  cc ON gc.gi_country_id = cc.gi_country_id
       WHERE gc.estimation_id = :id
       ORDER BY c.country_name, cc.year_index
    ]');
  COMMIT;
END;
/


-- ================================================================
-- COUNTRY COLA SAVE  POST /oc/estimations/:id/country-cola/save
-- Body: {"user":"...", "countries":[{countryId, cola:[{yearIndex,
--   contractorColaPct, annualRateDiscountPct},...]},...]}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/country-cola/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/country-cola/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body   CLOB   := :body_text;
  l_user   VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_gc_id  NUMBER;
  l_cnt    NUMBER := 0;
BEGIN
  -- Iterate countries
  FOR cty IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.countries[*]' COLUMNS (
        country_id NUMBER PATH '$.countryId',
        cola       CLOB   FORMAT JSON PATH '$.cola'
      )) jt
  ) LOOP
    -- Ensure GI_COUNTRY row exists
    BEGIN
      SELECT gi_country_id INTO l_gc_id
        FROM oc_est_gi_country
       WHERE estimation_id = :id AND country_id = cty.country_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        INSERT INTO oc_est_gi_country (estimation_id, country_id, created_by)
        VALUES (:id, cty.country_id, l_user)
        RETURNING gi_country_id INTO l_gc_id;
    END;

    -- Upsert COLA rows for this country
    FOR cr IN (
      SELECT jt2.*
        FROM JSON_TABLE(cty.cola, '$[*]' COLUMNS (
          year_index              NUMBER PATH '$.yearIndex',
          contractor_cola_pct     NUMBER PATH '$.contractorColaPct',
          annual_rate_discount_pct NUMBER PATH '$.annualRateDiscountPct'
        )) jt2
    ) LOOP
      MERGE INTO oc_est_gi_country_cola dest
      USING (SELECT l_gc_id AS gid, cr.year_index AS yi FROM DUAL) src
      ON (dest.gi_country_id = src.gid AND dest.year_index = src.yi)
      WHEN MATCHED THEN UPDATE SET
        contractor_cola_pct      = NVL(cr.contractor_cola_pct,      dest.contractor_cola_pct),
        annual_rate_discount_pct = NVL(cr.annual_rate_discount_pct, dest.annual_rate_discount_pct),
        updated_by = l_user, updated_on = SYSTIMESTAMP
      WHEN NOT MATCHED THEN INSERT (
        gi_country_id, year_index, contractor_cola_pct, annual_rate_discount_pct, created_by
      ) VALUES (
        l_gc_id, cr.year_index,
        NVL(cr.contractor_cola_pct,0), NVL(cr.annual_rate_discount_pct,0), l_user
      );
      l_cnt := l_cnt + 1;
    END LOOP;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"saved":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- ADJUST REVENUE  GET /oc/estimations/:id/adjust-revenue
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/adjust-revenue');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/adjust-revenue', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT adj_id, estimation_id, adjusted_revenue, discount_pct,
             apply_uniformly, updated_by,
             TO_CHAR(updated_on,'YYYY-MM-DD HH24:MI:SS') AS updated_on
        FROM oc_est_adjust_revenue
       WHERE estimation_id = :id
    ]');
  COMMIT;
END;
/


-- ================================================================
-- ADJUST REVENUE SAVE  POST /oc/estimations/:id/adjust-revenue/save
-- Body: {"user":"...", "adjustedRevenue":9000000, "discountPct":5.0,
--        "applyUniformly":"Y"}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/adjust-revenue/save');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/adjust-revenue/save', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
BEGIN
  MERGE INTO oc_est_adjust_revenue dest
  USING (SELECT :id AS estimation_id FROM DUAL) src
  ON (dest.estimation_id = src.estimation_id)
  WHEN MATCHED THEN UPDATE SET
    adjusted_revenue = TO_NUMBER(JSON_VALUE(l_body,'$.adjustedRevenue')),
    discount_pct     = TO_NUMBER(JSON_VALUE(l_body,'$.discountPct')),
    apply_uniformly  = JSON_VALUE(l_body,'$.applyUniformly'),
    updated_by       = l_user,
    updated_on       = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT (
    estimation_id, adjusted_revenue, discount_pct, apply_uniformly, updated_by, updated_on
  ) VALUES (
    :id,
    TO_NUMBER(JSON_VALUE(l_body,'$.adjustedRevenue')),
    TO_NUMBER(JSON_VALUE(l_body,'$.discountPct')),
    JSON_VALUE(l_body,'$.applyUniformly'),
    l_user, SYSTIMESTAMP
  );
  COMMIT; HTP.P('{"status":"saved"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- CORP ROLES LOV  GET /oc/estimations/corp-roles
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => 'corp-roles');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => 'corp-roles', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT role_id, role_code, role_name, grade, status
        FROM oc_corp_role_master
       WHERE status = 'Active'
       ORDER BY role_name
    ]');
  COMMIT;
END;
/


-- ================================================================
-- CORP RATES LOV  GET /oc/estimations/corp-rates
-- Filterable by role_id and/or country_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => 'corp-rates');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => 'corp-rates', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT cr.rate_id, cr.role_id, rm.role_name, rm.role_code,
             cr.country_id, c.country_name,
             cr.currency_code,
             cr.cost_per_month, cr.cost_per_hr,
             cr.margin_pct,     cr.revenue_rate_per_hr,
             TO_CHAR(cr.effective_start_date,'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(cr.effective_end_date,  'YYYY-MM-DD') AS effective_end_date
        FROM oc_corp_rate_master cr
        JOIN oc_corp_role_master rm ON cr.role_id    = rm.role_id
        JOIN oc_country          c  ON cr.country_id = c.country_id
       WHERE (:roleId    IS NULL OR cr.role_id    = TO_NUMBER(:roleId))
         AND (:countryId IS NULL OR cr.country_id = TO_NUMBER(:countryId))
         AND cr.status = 'Active'
         AND (cr.effective_end_date IS NULL OR cr.effective_end_date >= TRUNC(SYSDATE))
       ORDER BY rm.role_name, c.country_name
    ]');
  COMMIT;
END;
/

-- ================================================================
-- APPROVE L1  POST /oc/estimations/:id/approve-l1
-- Moves estimation from PendingL1 → PendingL2
-- Body: {"actor":"...", "comments":"..."}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/approve-l1');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/approve-l1', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.actor'), JSON_VALUE(l_body,'$.user'));
  l_note  VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
BEGIN
  pkg_oc_estimation.approve_estimation(:id, NVL(l_actor,'system'), 1, l_note);
  HTP.P('{"status":"PendingL2"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- APPROVE L2  POST /oc/estimations/:id/approve-l2
-- Moves estimation from PendingL2 → Approved (final Finance sign-off)
-- Body: {"actor":"...", "comments":"..."}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/approve-l2');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/approve-l2', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.actor'), JSON_VALUE(l_body,'$.user'));
  l_note  VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
BEGIN
  pkg_oc_estimation.approve_estimation(:id, NVL(l_actor,'system'), 2, l_note);
  HTP.P('{"status":"Approved"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- COMPUTE P&L  POST /oc/estimations/:id/compute-pnl
-- Recomputes monthly P&L snapshot (alias for /save — same package call)
-- Body: {"actor":"..."} (optional)
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/compute-pnl');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation', p_pattern => ':id/compute-pnl', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_actor VARCHAR2(100) := NVL(
    JSON_VALUE(:body_text,'$.actor'),
    JSON_VALUE(:body_text,'$.user')
  );
BEGIN
  pkg_oc_estimation.save_estimation(:id, NVL(l_actor,'system'));
  HTP.P('{"status":"computed","estimationId":' || :id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- VOL MONTHLY (ALL LINES)  GET /oc/estimations/:id/vol-monthly
-- Returns every monthly volume row for all active vol-lines of
-- the estimation, keyed by line_id + rate_card_line_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-monthly');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/vol-monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT vm.monthly_id,
             vm.line_id,
             vl.line_no,
             vl.rate_card_line_id,
             vl.monthly_estimated_volume,
             vm.period_year,
             vm.period_month,
             vm.month_index,
             vm.est_volume,
             vm.est_revenue
        FROM oc_est_vol_monthly vm
        JOIN oc_est_vol_line    vl ON vm.line_id = vl.line_id
       WHERE vl.estimation_id = :id
         AND vl.is_active = 'Y'
       ORDER BY vl.line_no, vm.period_year, vm.period_month
    ]');
  COMMIT;
END;
/


-- ==============================================================
-- GET :id/pnl-by-year
-- Returns oc_est_pnl_monthly aggregated by year_index
-- (year_index computed inline using same logic as get_year_index)
-- ==============================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/pnl-by-year');
  ORDS.define_handler(
    p_module_name    => 'oc.estimation',
    p_pattern        => ':id/pnl-by-year',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
      WITH dated AS (
        SELECT p.*,
               CASE
                 WHEN e.transition_end_date IS NOT NULL
                  AND TO_DATE(p.period_year||'-'||LPAD(p.period_month,2,'0')||'-01','YYYY-MM-DD')
                      <= TRUNC(e.transition_end_date,'MM') THEN 0
                 ELSE LEAST(7, GREATEST(1, CEIL(
                   MONTHS_BETWEEN(
                     TO_DATE(p.period_year||'-'||LPAD(p.period_month,2,'0')||'-01','YYYY-MM-DD'),
                     NVL(TRUNC(e.transition_end_date,'MM'),
                         ADD_MONTHS(TRUNC(e.start_date,'MM'),-1))
                   ) / 12
                 )))
               END AS year_index
          FROM oc_est_pnl_monthly p
          JOIN oc_estimation      e ON e.estimation_id = p.estimation_id
         WHERE p.estimation_id = :id
      )
      SELECT year_index,
             COUNT(*)                      AS month_count,
             ROUND(AVG(headcount_total),4) AS head_count,
             SUM(labor_revenue)            AS labor_revenue,
             SUM(volume_revenue)           AS volume_revenue,
             SUM(gross_revenue)            AS gross_revenue,
             SUM(discount)                 AS discount,
             SUM(net_revenue)              AS net_revenue,
             SUM(resource_cost)            AS resource_cost,
             SUM(other_direct_labor)       AS other_direct_labor,
             SUM(other_direct_non_labor)   AS other_direct_non_labor,
             SUM(total_direct_cost)        AS total_direct_cost,
             SUM(direct_gm)                AS direct_gm,
             SUM(travel_cost)              AS travel_cost,
             SUM(contingency_cost)         AS contingency_cost,
             SUM(commission_cost)          AS commission_cost,
             SUM(innovation_cost)          AS innovation_cost,
             SUM(mgmt_overhead)            AS mgmt_overhead,
             SUM(gross_margin)             AS gross_margin,
             SUM(sga_cost)                 AS sga_cost,
             SUM(total_cost)               AS total_cost,
             SUM(operating_margin)         AS operating_margin,
             SUM(billed_hrs)               AS billed_hrs,
             SUM(working_hrs)              AS working_hrs
        FROM dated
       GROUP BY year_index
       ORDER BY year_index
    ]');
  COMMIT;
END;
/

-- ================================================================
-- T&M LINES  GET /oc/estimations/:id/tm-lines
-- Returns the rate card's labor lines for a Labor / T&M estimation.
-- Includes effective dates so the UI can display the rate validity
-- window alongside each role / bill rate.
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/tm-lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/tm-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ll.line_id        AS rc_labor_line_id,
             ll.line_no,
             ll.role_catalogue_id,
             ll.role_name,
             ll.band_grade,
             ll.country,
             ll.uom,
             ll.uom_bill_rate,
             ll.bill_rate_per_hour,
             TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD') AS effective_end_date
        FROM oc_rc_labor_line ll
        JOIN oc_estimation    est ON est.rate_card_id = ll.rate_card_id
       WHERE est.estimation_id = :id
         AND est.model         = 'Labor / T&M'
       ORDER BY ll.line_no
    ]');
  COMMIT;
END;
/


-- ================================================================
-- T&M SEED  POST /oc/estimations/:id/rls/seed-from-rc
-- Auto-populates RLS lines from the linked T&M rate card's labor
-- lines.  Each labor line becomes one RLS row; bill rate, UOM, and
-- effective dates are carried over.  Existing RLS lines keyed by the
-- same rc_labor_line_id are updated (not duplicated).
-- Body: {"user":"...", "defaultResourceCount":1,
--        "defaultBillingStatus":"Billable",
--        "defaultResourceType":"Employee", "defaultCountryId":<n>}
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rls/seed-from-rc');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rls/seed-from-rc', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body           CLOB          := :body_text;
  l_user           VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'), 'system');
  l_def_count      NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.defaultResourceCount')), 1);
  l_def_bill_st    VARCHAR2(20)  := NVL(JSON_VALUE(l_body,'$.defaultBillingStatus'),  'Billable');
  l_def_res_type   VARCHAR2(20)  := NVL(JSON_VALUE(l_body,'$.defaultResourceType'),   'Employee');
  l_def_country_id NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.defaultCountryId'));

  l_rc_id    NUMBER;
  l_model    VARCHAR2(30);
  l_start    DATE;
  l_end      DATE;
  l_cnt      NUMBER := 0;
  l_cty_id   NUMBER;
  l_crole_id NUMBER;
  l_crate    NUMBER;
BEGIN
  SELECT rate_card_id, model, start_date, end_date
    INTO l_rc_id, l_model, l_start, l_end
    FROM oc_estimation
   WHERE estimation_id = :id;

  IF l_model != 'Labor / T&M' THEN
    :status_code := 400;
    HTP.P('{"error":"seed-from-rc is only valid for Labor / T&M estimations"}');
    RETURN;
  END IF;

  IF l_rc_id IS NULL THEN
    -- Fallback: find rate card by opportunity_name + client_id
    BEGIN
      SELECT rc.rate_card_id INTO l_rc_id
        FROM oc_rate_card rc
        JOIN oc_estimation est ON est.estimation_id = :id
       WHERE rc.client_id        = est.client_id
         AND rc.opportunity_name = est.opportunity_name
         AND rc.revenue_model    = 'Labor / T&M'
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
    END;
  END IF;

  IF l_rc_id IS NULL THEN
    :status_code := 400;
    HTP.P('{"error":"Estimation has no linked rate card"}');
    RETURN;
  END IF;

  FOR ll IN (
    SELECT line_id AS rc_labor_line_id,
           role_catalogue_id,
           role_name, band_grade, country,
           bill_rate_per_hour,
           uom, uom_bill_rate,
           NVL(effective_start_date, l_start) AS eff_start,
           NVL(effective_end_date,   l_end)   AS eff_end
      FROM oc_rc_labor_line
     WHERE rate_card_id = l_rc_id
     ORDER BY line_no
  ) LOOP
    /* Resolve country */
    IF l_def_country_id IS NOT NULL THEN
      l_cty_id := l_def_country_id;
    ELSE
      BEGIN
        SELECT country_id INTO l_cty_id
          FROM oc_country
         WHERE UPPER(country_name) = UPPER(ll.country) AND ROWNUM = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_cty_id := NULL;
      END;
    END IF;

    /* Match corp role by role name; fall back to any active role */
    BEGIN
      SELECT role_id INTO l_crole_id
        FROM oc_corp_role_master
       WHERE UPPER(role_name) = UPPER(ll.role_name)
         AND status = 'Active' AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      BEGIN
        SELECT MIN(role_id) INTO l_crole_id
          FROM oc_corp_role_master WHERE status = 'Active';
      EXCEPTION WHEN NO_DATA_FOUND THEN l_crole_id := NULL;
      END;
    END;

    /* Resolve corp cost rate for this role + country */
    BEGIN
      SELECT cost_per_hr INTO l_crate
        FROM oc_corp_rate_master
       WHERE role_id    = l_crole_id
         AND country_id = l_cty_id
         AND status     = 'Active'
         AND (effective_end_date IS NULL OR effective_end_date >= TRUNC(SYSDATE))
         AND ROWNUM = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      l_crate := NULL;
    END;

    MERGE INTO oc_est_rls_line dest
    USING (SELECT :id AS eid, ll.rc_labor_line_id AS llid FROM DUAL) src
    ON (dest.estimation_id = src.eid AND dest.rc_labor_line_id = src.llid
        AND dest.is_active = 'Y')
    WHEN MATCHED THEN UPDATE SET
      role_id              = l_crole_id,
      role_name            = ll.role_name,
      corp_rate_per_hr     = l_crate,
      bill_rate_per_hr     = ll.bill_rate_per_hour,
      country_id           = l_cty_id,
      eff_start_date       = ll.eff_start,
      eff_end_date         = ll.eff_end,
      updated_by           = l_user,
      updated_on           = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, role_id, role_name, grade,
      client_role_id, resource_type, billing_status,
      country_id, resource_count, allocation_pct,
      billable_hrs_per_day, utilization_pct,
      bill_rate_per_hr, corp_rate_per_hr,
      eff_start_date, eff_end_date,
      rc_labor_line_id, created_by
    ) VALUES (
      :id,
      (SELECT NVL(MAX(line_no), 0) + 1 FROM oc_est_rls_line WHERE estimation_id = :id),
      l_crole_id,
      ll.role_name,
      ll.band_grade,
      ll.role_catalogue_id,
      l_def_res_type,
      l_def_bill_st,
      l_cty_id,
      l_def_count,
      100, 8, 100,
      ll.bill_rate_per_hour, l_crate,
      ll.eff_start, ll.eff_end,
      ll.rc_labor_line_id, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"seeded":' || l_cnt || ',"estimationId":' || :id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- RC CLIENT ROLES  GET /oc/estimations/:id/rc-client-roles
-- Returns distinct role_name values from the labour lines of the
-- estimation's linked rate card. Used to filter the RLS Client Role
-- dropdown to only roles configured on the rate card.
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rc-client-roles');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rc-client-roles', p_method => 'GET',
    p_source_type   => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT DISTINCT
             lbl.role_catalogue_id AS role_id,
             lbl.role_name         AS role_name,
             lbl.band_grade        AS grade,
             lbl.country           AS country,
             TO_CHAR(lbl.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(lbl.effective_end_date,   'YYYY-MM-DD') AS effective_end_date
        FROM oc_rc_labor_line lbl
        JOIN oc_estimation    e   ON e.rate_card_id = lbl.rate_card_id
       WHERE e.estimation_id = :id
         AND lbl.role_name   IS NOT NULL
       ORDER BY lbl.role_name
    ]');
  COMMIT;
END;
/


-- ================================================================
-- RC BILL RATE LOOKUP  GET /oc/estimations/:id/rc-bill-rate
-- Returns bill_rate_per_hr directly from the RC labour line
-- matching role_catalogue_id + country_id.
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation',
    p_pattern => ':id/rc-bill-rate');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/rc-bill-rate', p_method => 'GET',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => '',
    p_source => q'~
DECLARE
  l_est_id       NUMBER := :id;
  l_corp_role_id NUMBER;
  l_country_id   NUMBER;
  l_rc_id        NUMBER;
  l_country_nm   VARCHAR2(50);
  l_bill_rate    NUMBER;
BEGIN
  BEGIN l_corp_role_id := TO_NUMBER(NVL(:role_catalogue_id, :corp_role_id)); EXCEPTION WHEN OTHERS THEN l_corp_role_id := NULL; END;
  BEGIN l_country_id   := TO_NUMBER(:country_id);                            EXCEPTION WHEN OTHERS THEN l_country_id   := NULL; END;

  IF l_corp_role_id IS NULL OR l_country_id IS NULL THEN
    HTP.P('{"bill_rate_per_hour":null}'); RETURN;
  END IF;

  BEGIN
    SELECT rate_card_id INTO l_rc_id
      FROM oc_estimation WHERE estimation_id = l_est_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    HTP.P('{"bill_rate_per_hour":null}'); RETURN;
  END;

  IF l_rc_id IS NULL THEN
    HTP.P('{"bill_rate_per_hour":null}'); RETURN;
  END IF;

  BEGIN
    SELECT country_name INTO l_country_nm
      FROM oc_country WHERE country_id = l_country_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN l_country_nm := NULL; END;

  IF l_country_nm IS NULL THEN
    HTP.P('{"bill_rate_per_hour":null}'); RETURN;
  END IF;

  BEGIN
    SELECT bill_rate_per_hour INTO l_bill_rate
      FROM oc_rc_labor_line
     WHERE rate_card_id      = l_rc_id
       AND role_catalogue_id = l_corp_role_id
       AND UPPER(country)    = UPPER(l_country_nm)
       AND ROWNUM            = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN l_bill_rate := NULL; END;

  HTP.P('{"bill_rate_per_hour":' || NVL(TO_CHAR(l_bill_rate), 'null') || '}');
EXCEPTION WHEN OTHERS THEN
  HTP.P('{"bill_rate_per_hour":null,"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- APPLY UNIFORM DISCOUNT  POST /oc/estimations/:id/apply-discount
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/apply-discount');

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/apply-discount',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body         CLOB          := :body_text;
  l_user         VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_disc_pct     NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.discountPct')),0);
  l_adj_rev      NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.adjustedRevenue'));
  l_factor       NUMBER;
  l_rc_id        NUMBER;
  l_model        VARCHAR2(50);
  l_mil_total    NUMBER := 0;
  l_rls_rows     NUMBER := 0;
  l_lab_rows     NUMBER := 0;
  l_mil_rows     NUMBER := 0;
BEGIN
  IF l_disc_pct < 0 OR l_disc_pct >= 100 THEN
    :status_code := 400;
    HTP.P('{"error":"discountPct must be between 0 and 99.999"}');
    RETURN;
  END IF;

  l_factor := 1 - (l_disc_pct / 100);

  SELECT rate_card_id, model
    INTO l_rc_id, l_model
    FROM oc_estimation
   WHERE estimation_id = :id;

  IF l_rc_id IS NOT NULL THEN
    UPDATE oc_rc_labor_line
    SET    uom_bill_rate      = ROUND(uom_bill_rate * l_factor, 4),
           bill_rate_per_hour = CASE
                                  WHEN NVL(bill_rate_per_hour, 0) > 0
                                  THEN ROUND(bill_rate_per_hour * l_factor, 4)
                                  ELSE bill_rate_per_hour
                                END,
           updated_by         = l_user,
           updated_on         = SYSTIMESTAMP
    WHERE  rate_card_id       = l_rc_id
      AND  uom_bill_rate      > 0;
    l_lab_rows := SQL%ROWCOUNT;
  END IF;

  UPDATE oc_est_rls_line
  SET    bill_rate_per_hr = CASE
                              WHEN NVL(bill_rate_per_hr, 0) > 0
                              THEN ROUND(bill_rate_per_hr * l_factor, 4)
                              ELSE bill_rate_per_hr
                            END,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP
  WHERE  estimation_id    = :id
    AND  is_active        = 'Y'
    AND  NVL(bill_rate_per_hr, 0) > 0;
  l_rls_rows := SQL%ROWCOUNT;

  IF l_rc_id IS NOT NULL AND l_model IN ('Capacity','Milestone') THEN
    UPDATE oc_rc_milestone
    SET    fixed_amount   = ROUND(fixed_amount * l_factor, 2),
           updated_by     = l_user,
           updated_on     = SYSTIMESTAMP
    WHERE  rate_card_id   = l_rc_id
      AND  accrual_status NOT IN ('Cancelled')
      AND  fixed_amount   > 0;
    l_mil_rows := SQL%ROWCOUNT;

    SELECT NVL(SUM(fixed_amount), 0)
      INTO l_mil_total
      FROM oc_rc_milestone
     WHERE rate_card_id   = l_rc_id
       AND accrual_status NOT IN ('Cancelled');

    UPDATE oc_rate_card
    SET    estimated_revenue = l_mil_total,
           updated_by        = l_user,
           updated_on        = SYSTIMESTAMP
    WHERE  rate_card_id      = l_rc_id;
  END IF;

  MERGE INTO oc_est_adjust_revenue dest
  USING (SELECT :id AS estimation_id FROM DUAL) src
  ON (dest.estimation_id = src.estimation_id)
  WHEN MATCHED THEN UPDATE SET
    adjusted_revenue = l_adj_rev,
    discount_pct     = 0,
    apply_uniformly  = 'Y',
    updated_by       = l_user,
    updated_on       = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT (
    estimation_id, adjusted_revenue, discount_pct, apply_uniformly, updated_by, updated_on
  ) VALUES (
    :id, l_adj_rev, 0, 'Y', l_user, SYSTIMESTAMP
  );

  pkg_oc_estimation.save_estimation(p_estimation_id => :id, p_user => l_user);

  COMMIT;
  HTP.P('{"status":"applied"' ||
        ',"rlsRows":'        || l_rls_rows  ||
        ',"labourLineRows":' || l_lab_rows  ||
        ',"milestoneRows":'  || l_mil_rows  ||
        ',"newRevenue":'     || CASE WHEN l_mil_total > 0 THEN l_mil_total ELSE l_adj_rev END ||
        '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


PROMPT >> models/estimation/09_ords.sql complete.
PROMPT >> Module: oc.estimation  Base: /oc/estimations/
PROMPT >> Lifecycle: list, :id, create, :id/update, :id/save, :id/submit
PROMPT >>            :id/approve, :id/reject, :id/cancel, :id/copy, :id/history
PROMPT >> Data:      :id/pnl, :id/pnl-by-year, :id/rls/*, :id/other-costs/*,
PROMPT >>            :id/vol-lines/*, :id/general-inputs, :id/country-cola
PROMPT >>            :id/adjust-revenue, corp-roles, corp-rates
PROMPT >> T&M:       :id/tm-lines, :id/rls/seed-from-rc
PROMPT >> Features:  :id/rc-client-roles, :id/rc-bill-rate, :id/apply-discount
