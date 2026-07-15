--==============================================================
-- migrations/52_estimation_lite.sql
-- O2C Platform — Estimation Lite (month-by-month Milestone estimation / BTG feeder)
--
-- Tables:
--   OC_EST_LITE_HEADER  — one row per estimation (client/opp/project/dates/status)
--   OC_EST_LITE_MONTH   — one row per month (efforts, cost/hr, rate/hr)
--
-- ORDS module oc.estlite (base /oc/estlite/):
--   GET  estimations            list headers
--   GET  estimations/:ref       one header + its months
--   POST estimations            upsert header (by ref, auto-generated if absent)
--                               + replace months
--
-- Idempotent. Depends on: core masters (customer/opportunity/project).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- Step 1: tables
BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_lite_header (
      est_lite_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ref              VARCHAR2(40)  NOT NULL,
      client_id        NUMBER,
      client_name      VARCHAR2(200),
      opportunity_id   NUMBER,
      opportunity_code VARCHAR2(60),
      opportunity_name VARCHAR2(200),
      project_id       NUMBER,
      project_number   VARCHAR2(60),
      project_name     VARCHAR2(200),
      revenue_model    VARCHAR2(30)  DEFAULT 'Milestone',
      currency_code    VARCHAR2(10),
      est_start_date   DATE,
      est_end_date     DATE,
      version          VARCHAR2(20)  DEFAULT 'v0.1',
      status           VARCHAR2(20)  DEFAULT 'Draft',
      created_by       VARCHAR2(100),
      created_on       TIMESTAMP     DEFAULT SYSTIMESTAMP,
      updated_by       VARCHAR2(100),
      updated_on       TIMESTAMP,
      CONSTRAINT uk_est_lite_ref UNIQUE (ref)
    )]';
  DBMS_OUTPUT.PUT_LINE('OC_EST_LITE_HEADER created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN DBMS_OUTPUT.PUT_LINE('OC_EST_LITE_HEADER exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_lite_month (
      line_id      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      est_lite_id  NUMBER NOT NULL,
      period_year  NUMBER,
      period_month NUMBER,
      efforts      NUMBER,
      cost_per_hr  NUMBER,
      rate_per_hr  NUMBER,
      CONSTRAINT fk_est_lite_month FOREIGN KEY (est_lite_id)
        REFERENCES oc_est_lite_header (est_lite_id) ON DELETE CASCADE
    )]';
  DBMS_OUTPUT.PUT_LINE('OC_EST_LITE_MONTH created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN DBMS_OUTPUT.PUT_LINE('OC_EST_LITE_MONTH exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT -- Step 2: ORDS module
BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.estlite'); EXCEPTION WHEN OTHERS THEN NULL; END;
/
BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.estlite',
    p_base_path      => '/oc/estlite/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'O2C Estimation Lite (Milestone month-by-month estimation).');
  COMMIT;
END;
/

-- GET estimations — list headers
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estlite', p_pattern => 'estimations');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estlite', p_pattern => 'estimations', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ref, client_name, opportunity_name, project_name, revenue_model,
             currency_code,
             TO_CHAR(est_start_date,'YYYY-MM-DD') AS start_date,
             TO_CHAR(est_end_date,'YYYY-MM-DD')   AS end_date,
             version, status
        FROM oc_est_lite_header
       ORDER BY est_lite_id DESC
    ]');
  COMMIT;
END;
/

-- GET estimations/:ref — one header + months
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estlite', p_pattern => 'estimations/:ref');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estlite', p_pattern => 'estimations/:ref', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_id   NUMBER;
  l_json CLOB;
  l_mon  CLOB := '[]';
BEGIN
  SELECT est_lite_id INTO l_id FROM oc_est_lite_header WHERE ref = :ref;

  SELECT JSON_ARRAYAGG(
           JSON_OBJECT('periodYear' VALUE period_year, 'periodMonth' VALUE period_month,
                       'efforts' VALUE efforts, 'costPerHr' VALUE cost_per_hr,
                       'ratePerHr' VALUE rate_per_hr)
           ORDER BY period_year, period_month RETURNING CLOB)
    INTO l_mon FROM oc_est_lite_month WHERE est_lite_id = l_id;

  SELECT JSON_OBJECT(
           'ref' VALUE ref, 'clientId' VALUE client_id, 'clientName' VALUE client_name,
           'opportunityId' VALUE opportunity_id, 'opportunityCode' VALUE opportunity_code,
           'opportunityName' VALUE opportunity_name,
           'projectId' VALUE project_id, 'projectNumber' VALUE project_number, 'projectName' VALUE project_name,
           'revenueModel' VALUE revenue_model, 'currencyCode' VALUE currency_code,
           'startDate' VALUE TO_CHAR(est_start_date,'YYYY-MM-DD'),
           'endDate'   VALUE TO_CHAR(est_end_date,'YYYY-MM-DD'),
           'version' VALUE version, 'status' VALUE status RETURNING CLOB)
    INTO l_json FROM oc_est_lite_header WHERE est_lite_id = l_id;

  HTP.P('{"header":' || l_json || ',"months":' || NVL(l_mon,'[]') || '}');
EXCEPTION WHEN NO_DATA_FOUND THEN
  :status_code := 404; HTP.P('{"error":"Not found"}');
WHEN OTHERS THEN
  :status_code := 400; HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- POST estimations — upsert header (by ref) + replace months
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estlite', p_pattern => 'estimations', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_ref  VARCHAR2(40) := JSON_VALUE(l_body, '$.ref');
  l_user VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.user'),'VBCS');
  l_id   NUMBER;
  l_seq  NUMBER;
BEGIN
  IF l_ref IS NULL THEN
    SELECT COUNT(*)+1 INTO l_seq FROM oc_est_lite_header;
    l_ref := 'ESTL-' || TO_CHAR(SYSDATE,'YYYY') || '-' || LPAD(l_seq,3,'0');
  END IF;

  MERGE INTO oc_est_lite_header h
  USING (SELECT l_ref AS ref FROM dual) s ON (h.ref = s.ref)
  WHEN MATCHED THEN UPDATE SET
    client_id = JSON_VALUE(l_body,'$.clientId' RETURNING NUMBER),
    client_name = JSON_VALUE(l_body,'$.clientName'),
    opportunity_id = JSON_VALUE(l_body,'$.opportunityId' RETURNING NUMBER),
    opportunity_code = JSON_VALUE(l_body,'$.opportunityCode'),
    opportunity_name = JSON_VALUE(l_body,'$.opportunityName'),
    project_id = JSON_VALUE(l_body,'$.projectId' RETURNING NUMBER),
    project_number = JSON_VALUE(l_body,'$.projectNumber'),
    project_name = JSON_VALUE(l_body,'$.projectName'),
    revenue_model = NVL(JSON_VALUE(l_body,'$.revenueModel'),'Milestone'),
    currency_code = JSON_VALUE(l_body,'$.currencyCode'),
    est_start_date = TO_DATE(JSON_VALUE(l_body,'$.startDate'),'YYYY-MM-DD'),
    est_end_date   = TO_DATE(JSON_VALUE(l_body,'$.endDate'),'YYYY-MM-DD'),
    version = NVL(JSON_VALUE(l_body,'$.version'),'v0.1'),
    status  = NVL(JSON_VALUE(l_body,'$.status'),'Draft'),
    updated_by = l_user, updated_on = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT
    (ref, client_id, client_name, opportunity_id, opportunity_code, opportunity_name,
     project_id, project_number, project_name, revenue_model, currency_code,
     est_start_date, est_end_date, version, status, created_by)
  VALUES
    (l_ref, JSON_VALUE(l_body,'$.clientId' RETURNING NUMBER), JSON_VALUE(l_body,'$.clientName'),
     JSON_VALUE(l_body,'$.opportunityId' RETURNING NUMBER), JSON_VALUE(l_body,'$.opportunityCode'),
     JSON_VALUE(l_body,'$.opportunityName'),
     JSON_VALUE(l_body,'$.projectId' RETURNING NUMBER), JSON_VALUE(l_body,'$.projectNumber'),
     JSON_VALUE(l_body,'$.projectName'), NVL(JSON_VALUE(l_body,'$.revenueModel'),'Milestone'),
     JSON_VALUE(l_body,'$.currencyCode'),
     TO_DATE(JSON_VALUE(l_body,'$.startDate'),'YYYY-MM-DD'),
     TO_DATE(JSON_VALUE(l_body,'$.endDate'),'YYYY-MM-DD'),
     NVL(JSON_VALUE(l_body,'$.version'),'v0.1'), NVL(JSON_VALUE(l_body,'$.status'),'Draft'), l_user);

  SELECT est_lite_id INTO l_id FROM oc_est_lite_header WHERE ref = l_ref;

  DELETE FROM oc_est_lite_month WHERE est_lite_id = l_id;
  INSERT INTO oc_est_lite_month (est_lite_id, period_year, period_month, efforts, cost_per_hr, rate_per_hr)
  SELECT l_id,
         jt.period_year, jt.period_month, jt.efforts, jt.cost_per_hr, jt.rate_per_hr
    FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
           period_year  NUMBER PATH '$.periodYear',
           period_month NUMBER PATH '$.periodMonth',
           efforts      NUMBER PATH '$.efforts',
           cost_per_hr  NUMBER PATH '$.costPerHr',
           rate_per_hr  NUMBER PATH '$.ratePerHr')) jt;

  COMMIT;
  :status_code := 201;
  HTP.P('{"ref":"' || l_ref || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('oc.estlite module defined.');
END;
/

PROMPT >> 52_estimation_lite.sql complete.
