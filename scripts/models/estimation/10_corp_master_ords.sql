--==============================================================
-- models/estimation/10_corp_master_ords.sql
-- O2C Platform — Corporate Master CRUD ORDS Module (oc.corp)
--
-- Base path: /oc/corp/
-- Endpoints:
--   GET    corp-roles            → list all (filterable by status, skill_complexity)
--   GET    corp-roles/:role_id   → single role
--   POST   corp-roles            → create role
--   PUT    corp-roles/:role_id   → update role
--   DELETE corp-roles/:role_id   → delete role (hard delete if no FK refs)
--
--   GET    corp-rates            → list all (filterable by role_id, country_id, status)
--   GET    corp-rates/:rate_id   → single rate
--   POST   corp-rates            → create rate
--   PUT    corp-rates/:rate_id   → update rate
--   DELETE corp-rates/:rate_id   → delete rate
--
-- Depends on: models/estimation/01_master_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.corp'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.corp',
    p_base_path      => '/oc/corp/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Corporate Role and Rate Master CRUD.');
  COMMIT;
END;
/


-- ================================================================
-- CORP ROLES  GET /oc/corp/corp-roles
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.corp', p_pattern => 'corp-roles');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT role_id, role_code, role_name, grade,
             skill_complexity, skills, status,
             TO_CHAR(created_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS created_on
        FROM oc_corp_role_master
       WHERE (:p_status           IS NULL OR status           = :p_status)
         AND (:p_skill_complexity IS NULL OR skill_complexity = :p_skill_complexity)
       ORDER BY role_name
    ]');
  COMMIT;
END;
/

-- POST /oc/corp/corp-roles
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body    CLOB := :body_text;
  l_id      NUMBER;
BEGIN
  INSERT INTO oc_corp_role_master (
    role_code, role_name, grade, skill_complexity, skills, status, created_by
  ) VALUES (
    UPPER(TRIM(JSON_VALUE(l_body, '$.roleCode'))),
    TRIM(JSON_VALUE(l_body, '$.roleName')),
    TRIM(JSON_VALUE(l_body, '$.grade')),
    JSON_VALUE(l_body, '$.skillComplexity'),
    TRIM(JSON_VALUE(l_body, '$.skills')),
    NVL(JSON_VALUE(l_body, '$.status'), 'Active'),
    NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER')
  ) RETURNING role_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"roleId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/


-- ================================================================
-- CORP ROLES  GET/PUT/DELETE /oc/corp/corp-roles/:role_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.corp', p_pattern => 'corp-roles/:role_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles/:role_id', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_item,
    p_source => q'[
      SELECT role_id, role_code, role_name, grade,
             skill_complexity, skills, status,
             TO_CHAR(created_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS created_on
        FROM oc_corp_role_master
       WHERE role_id = :role_id
    ]');
  COMMIT;
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles/:role_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body            CLOB         := :body_text;
  l_role_code       VARCHAR2(20) := UPPER(TRIM(JSON_VALUE(l_body, '$.roleCode')));
  l_role_name       VARCHAR2(200):= TRIM(JSON_VALUE(l_body, '$.roleName'));
  l_grade           VARCHAR2(50) := TRIM(JSON_VALUE(l_body, '$.grade'));
  l_skill_complexity VARCHAR2(20):= JSON_VALUE(l_body, '$.skillComplexity');
  l_skills          VARCHAR2(500):= TRIM(JSON_VALUE(l_body, '$.skills'));
  l_status          VARCHAR2(20) := JSON_VALUE(l_body, '$.status');
  l_updated_by      VARCHAR2(100):= NVL(JSON_VALUE(l_body, '$.updatedBy'), 'VBCS_USER');
BEGIN
  UPDATE oc_corp_role_master
     SET role_code        = NVL(l_role_code,        role_code),
         role_name        = NVL(l_role_name,        role_name),
         grade            = NVL(l_grade,            grade),
         skill_complexity = l_skill_complexity,
         skills           = l_skills,
         status           = NVL(l_status,           status),
         updated_by       = l_updated_by,
         updated_on       = SYSTIMESTAMP
   WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT; HTP.P('{"roleId":' || :role_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-roles/:role_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
DECLARE
  l_ref_count NUMBER := 0;
BEGIN
  SELECT COUNT(*) INTO l_ref_count
    FROM oc_corp_rate_master WHERE role_id = :role_id;
  IF l_ref_count > 0 THEN
    :status_code := 409;
    HTP.P('{"error":"Cannot delete: role has ' || l_ref_count || ' associated rate record(s). Remove rates first."}');
    RETURN;
  END IF;
  DELETE FROM oc_corp_role_master WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT; HTP.P('{"deleted":true}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/


-- ================================================================
-- CORP RATES  GET /oc/corp/corp-rates
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.corp', p_pattern => 'corp-rates');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT cr.rate_id,
             cr.role_id,      rm.role_code,  rm.role_name,  rm.grade,
             cr.country_id,   c.country_name,
             cr.currency_code,
             cr.cost_per_month,
             cr.cost_per_hr,
             cr.margin_pct,
             cr.revenue_rate_per_hr,
             TO_CHAR(cr.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(cr.effective_end_date,   'YYYY-MM-DD') AS effective_end_date,
             cr.status,
             TO_CHAR(cr.created_on, 'YYYY-MM-DD"T"HH24:MI:SS') AS created_on
        FROM oc_corp_rate_master cr
        JOIN oc_corp_role_master rm ON cr.role_id    = rm.role_id
        JOIN oc_country          c  ON cr.country_id = c.country_id
       WHERE (:p_role_id    IS NULL OR cr.role_id    = TO_NUMBER(:p_role_id))
         AND (:p_country_id IS NULL OR cr.country_id = TO_NUMBER(:p_country_id))
         AND (:p_status     IS NULL OR cr.status     = :p_status)
       ORDER BY rm.role_name, c.country_name, cr.effective_start_date
    ]');
  COMMIT;
END;
/

-- POST /oc/corp/corp-rates
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body          CLOB         := :body_text;
  l_id            NUMBER;
  l_cost_month    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.costPerMonth'));
  l_margin_pct    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.marginPct'));
  l_cost_hr       NUMBER;
  l_rev_hr        NUMBER;
BEGIN
  -- Derive cost/hr = cost_per_month / 168 (21 working days × 8 hrs)
  l_cost_hr := ROUND(l_cost_month / 168, 4);
  l_rev_hr  := ROUND(l_cost_hr * (1 + NVL(l_margin_pct, 0) / 100), 4);

  INSERT INTO oc_corp_rate_master (
    role_id, country_id, currency_code,
    cost_per_month, cost_per_hr, margin_pct, revenue_rate_per_hr,
    effective_start_date, effective_end_date, status, created_by
  ) VALUES (
    TO_NUMBER(JSON_VALUE(l_body, '$.roleId')),
    TO_NUMBER(JSON_VALUE(l_body, '$.countryId')),
    UPPER(TRIM(JSON_VALUE(l_body, '$.currencyCode'))),
    l_cost_month,
    l_cost_hr,
    l_margin_pct,
    l_rev_hr,
    TO_DATE(JSON_VALUE(l_body, '$.effectiveStartDate'), 'YYYY-MM-DD'),
    CASE WHEN JSON_VALUE(l_body, '$.effectiveEndDate') IS NOT NULL
         THEN TO_DATE(JSON_VALUE(l_body, '$.effectiveEndDate'), 'YYYY-MM-DD')
         ELSE NULL END,
    NVL(JSON_VALUE(l_body, '$.status'), 'Active'),
    NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER')
  ) RETURNING rate_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"rateId":' || l_id || ',"costPerHr":' || l_cost_hr || ',"revenueRatePerHr":' || l_rev_hr || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/


-- ================================================================
-- CORP RATES  GET/PUT/DELETE /oc/corp/corp-rates/:rate_id
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.corp', p_pattern => 'corp-rates/:rate_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates/:rate_id', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_item,
    p_source => q'[
      SELECT cr.rate_id,
             cr.role_id,      rm.role_code,  rm.role_name,  rm.grade,
             cr.country_id,   c.country_name,
             cr.currency_code,
             cr.cost_per_month,  cr.cost_per_hr,
             cr.margin_pct,      cr.revenue_rate_per_hr,
             TO_CHAR(cr.effective_start_date, 'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(cr.effective_end_date,   'YYYY-MM-DD') AS effective_end_date,
             cr.status
        FROM oc_corp_rate_master cr
        JOIN oc_corp_role_master rm ON cr.role_id    = rm.role_id
        JOIN oc_country          c  ON cr.country_id = c.country_id
       WHERE cr.rate_id = :rate_id
    ]');
  COMMIT;
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates/:rate_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body          CLOB         := :body_text;
  l_cost_month    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.costPerMonth'));
  l_margin_pct    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.marginPct'));
  l_role_id       NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.roleId'));
  l_country_id    NUMBER       := TO_NUMBER(JSON_VALUE(l_body, '$.countryId'));
  l_currency_code VARCHAR2(10) := UPPER(TRIM(JSON_VALUE(l_body, '$.currencyCode')));
  l_status        VARCHAR2(20) := JSON_VALUE(l_body, '$.status');
  l_updated_by    VARCHAR2(100):= NVL(JSON_VALUE(l_body, '$.updatedBy'), 'VBCS_USER');
  l_cost_hr       NUMBER;
  l_rev_hr        NUMBER;
BEGIN
  IF l_cost_month IS NOT NULL THEN
    l_cost_hr := ROUND(l_cost_month / 168, 4);
  END IF;
  IF l_cost_hr IS NOT NULL AND l_margin_pct IS NOT NULL THEN
    l_rev_hr := ROUND(l_cost_hr * (1 + l_margin_pct / 100), 4);
  END IF;

  UPDATE oc_corp_rate_master
     SET role_id              = NVL(l_role_id,        role_id),
         country_id           = NVL(l_country_id,     country_id),
         currency_code        = NVL(l_currency_code,  currency_code),
         cost_per_month       = NVL(l_cost_month,     cost_per_month),
         cost_per_hr          = NVL(l_cost_hr,        cost_per_hr),
         margin_pct           = NVL(l_margin_pct,     margin_pct),
         revenue_rate_per_hr  = NVL(l_rev_hr,         revenue_rate_per_hr),
         effective_start_date = NVL(
           TO_DATE(JSON_VALUE(l_body, '$.effectiveStartDate'), 'YYYY-MM-DD'),
           effective_start_date),
         effective_end_date   = CASE
           WHEN JSON_VALUE(l_body, '$.effectiveEndDate') IS NOT NULL
           THEN TO_DATE(JSON_VALUE(l_body, '$.effectiveEndDate'), 'YYYY-MM-DD')
           ELSE effective_end_date END,
         status               = NVL(l_status,         status),
         updated_by           = l_updated_by,
         updated_on           = SYSTIMESTAMP
   WHERE rate_id = :rate_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT; HTP.P('{"rateId":' || :rate_id || '}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.corp', p_pattern => 'corp-rates/:rate_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
DECLARE
  l_ref_count NUMBER := 0;
BEGIN
  SELECT COUNT(*) INTO l_ref_count
    FROM oc_est_rls_line
   WHERE corp_rate_per_hr IS NOT NULL
     AND role_id IN (
       SELECT role_id FROM oc_corp_rate_master WHERE rate_id = :rate_id
     )
     AND is_active = 'Y'
     AND ROWNUM = 1;
  DELETE FROM oc_corp_rate_master WHERE rate_id = :rate_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Not found"}');
  ELSE
    COMMIT; HTP.P('{"deleted":true}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;]');
  COMMIT;
END;
/

PROMPT >> models/estimation/10_corp_master_ords.sql complete.
PROMPT >> Module: oc.corp  Base: /oc/corp/
PROMPT >> Endpoints: corp-roles (GET/POST), corp-roles/:id (GET/PUT/DELETE)
PROMPT >>            corp-rates (GET/POST), corp-rates/:id (GET/PUT/DELETE)
