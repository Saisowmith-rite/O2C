--==============================================================
-- models/tm/05_ords.sql
-- O2C Platform — T&M ORDS Module (oc.tm)
--
-- Base path: /oc/tm/
-- Endpoints:
--   GET   roles                        → list roles (LOV, filterable by customer_id)
--   POST  roles/create                 → create role
--   PUT   roles/:role_id               → update role
--   GET   billable-hours               → billable hours LOV (filter: country, uom)
--   GET   :rc_id/labor-lines           → all labor lines for a rate card
--   POST  :rc_id/labor-lines/create    → add labor line
--   PUT   :rc_id/labor-lines/:line_id  → update labor line
--   POST  :rc_id/labor-lines/:line_id/delete → delete labor line
--   GET   :rc_id/tm-info               → get T&M additional info
--   POST  :rc_id/tm-info               → create or replace T&M additional info
--   GET   :rc_id/cola                  → list COLA entries
--   POST  :rc_id/cola/create           → add COLA entry
--   POST  :rc_id/cola/:cola_id/delete  → delete COLA entry
--   GET   :rc_id/discounts             → list discount slabs
--   POST  :rc_id/discounts             → replace all discount slabs
--
-- Full rebuild (DELETE_MODULE first).
-- Depends on: models/tm/01-04.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.tm'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.tm',
    p_base_path      => '/oc/tm/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC T&M model — roles, billable hours, labor lines, additional info.'
  );
  COMMIT;
END;
/


-- ── GET /oc/tm/roles ─────────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => 'roles');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => 'roles', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT r.role_id, r.customer_id, c.customer_name,
             r.role_name, r.band_grade, r.description, r.status
        FROM oc_role_catalogue r
        JOIN oc_customer c ON c.customer_id = r.customer_id
       WHERE (:customer_id IS NULL OR r.customer_id = :customer_id)
         AND (:status IS NULL OR r.status = :status)
       ORDER BY c.customer_name, UPPER(r.role_name), r.band_grade
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/roles/create ──────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => 'roles/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => 'roles/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_id   NUMBER;
BEGIN
  INSERT INTO oc_role_catalogue
    (customer_id, role_name, band_grade, description, status, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.customerId')),
    JSON_VALUE(l_body,'$.roleName'),
    JSON_VALUE(l_body,'$.bandGrade'),
    JSON_VALUE(l_body,'$.description'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING role_id INTO l_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"roleId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── PUT /oc/tm/roles/:role_id ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => 'roles/:role_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => 'roles/:role_id', p_method => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
BEGIN
  UPDATE oc_role_catalogue
     SET role_name   = NVL(JSON_VALUE(l_body,'$.roleName'),   role_name),
         band_grade  = NVL(JSON_VALUE(l_body,'$.bandGrade'),  band_grade),
         description = NVL(JSON_VALUE(l_body,'$.description'),description),
         status      = NVL(JSON_VALUE(l_body,'$.status'),     status),
         updated_by  = JSON_VALUE(l_body,'$.updatedBy'),
         updated_on  = SYSTIMESTAMP
   WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Role not found"}');
  ELSE COMMIT; HTP.P('{"status":"updated"}'); END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/tm/billable-hours ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => 'billable-hours');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => 'billable-hours', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT bh_id, country, uom, billable_hours,
             effective_from, effective_to, status
        FROM oc_billable_hours
       WHERE status = 'Active'
         AND (:country IS NULL OR country = :country)
         AND (:uom     IS NULL OR uom     = :uom)
       ORDER BY country, uom
    ]');
  COMMIT;
END;
/


-- ── GET /oc/tm/:rc_id/labor-lines ────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ll.line_id, ll.line_no, ll.role_catalogue_id,
             ll.role_name, ll.band_grade, ll.country,
             ll.uom, ll.uom_bill_rate, ll.bill_rate_per_hour,
             TO_CHAR(ll.effective_start_date,'YYYY-MM-DD') AS effective_start_date,
             TO_CHAR(ll.effective_end_date,  'YYYY-MM-DD') AS effective_end_date,
             ll.created_by, ll.created_on
        FROM oc_rc_labor_line ll
       WHERE ll.rate_card_id = :rc_id
       ORDER BY ll.line_no
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/labor-lines/create ────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/labor-lines/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB   := :body_text;
  l_line_id NUMBER;
  l_bph     NUMBER;
  l_country VARCHAR2(50)  := JSON_VALUE(l_body,'$.country');
  l_uom     VARCHAR2(30)  := JSON_VALUE(l_body,'$.uom');
  l_rate    NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.uomBillRate'));
  l_next_no NUMBER;
BEGIN
  SELECT NVL(MAX(line_no),0) + 1 INTO l_next_no
    FROM oc_rc_labor_line WHERE rate_card_id = :rc_id;

  SELECT billable_hours INTO l_bph
    FROM oc_billable_hours
   WHERE country = l_country AND uom = l_uom AND status = 'Active'
     AND effective_from = (SELECT MAX(effective_from) FROM oc_billable_hours
                            WHERE country = l_country AND uom = l_uom AND status = 'Active');
  l_bph := l_rate / l_bph;

  INSERT INTO oc_rc_labor_line (
    rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
    country, uom, uom_bill_rate, bill_rate_per_hour,
    effective_start_date, effective_end_date, created_by, created_on)
  VALUES (
    :rc_id,
    NVL(TO_NUMBER(JSON_VALUE(l_body,'$.lineNo')), l_next_no),
    TO_NUMBER(JSON_VALUE(l_body,'$.roleCatalogueId')),
    JSON_VALUE(l_body,'$.roleName'),
    JSON_VALUE(l_body,'$.bandGrade'),
    l_country, l_uom, l_rate, l_bph,
    CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
    CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
    JSON_VALUE(l_body,'$.createdBy'), SYSTIMESTAMP)
  RETURNING line_id INTO l_line_id;
  COMMIT;
  :status_code := 201;
  HTP.P('{"lineId":' || l_line_id || ',"billRatePerHour":' || l_bph || '}');
EXCEPTION WHEN NO_DATA_FOUND THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"Billable hours not found for country=' || l_country || ' uom=' || l_uom || '"}');
WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── PUT /oc/tm/:rc_id/labor-lines/:line_id ───────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines/:line_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/labor-lines/:line_id', p_method => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB   := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.updatedBy'), 'system');
  l_bph     NUMBER;
  l_country VARCHAR2(50) := JSON_VALUE(l_body,'$.country');
  l_uom     VARCHAR2(30) := JSON_VALUE(l_body,'$.uom');
  l_rate    NUMBER;
BEGIN
  SELECT NVL(uom_bill_rate, 0) INTO l_rate FROM oc_rc_labor_line
   WHERE line_id = :line_id AND rate_card_id = :rc_id;
  l_rate := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.uomBillRate')), l_rate);

  IF l_country IS NOT NULL AND l_uom IS NOT NULL THEN
    SELECT billable_hours INTO l_bph FROM oc_billable_hours
     WHERE country = l_country AND uom = l_uom AND status = 'Active'
       AND effective_from = (SELECT MAX(effective_from) FROM oc_billable_hours
                              WHERE country = l_country AND uom = l_uom AND status = 'Active');
    l_bph := l_rate / l_bph;
  END IF;

  UPDATE oc_rc_labor_line
     SET role_catalogue_id  = NVL(TO_NUMBER(JSON_VALUE(l_body,'$.roleCatalogueId')), role_catalogue_id),
         role_name          = NVL(JSON_VALUE(l_body,'$.roleName'),   role_name),
         band_grade         = NVL(JSON_VALUE(l_body,'$.bandGrade'),  band_grade),
         country            = NVL(l_country,  country),
         uom                = NVL(l_uom,      uom),
         uom_bill_rate      = l_rate,
         bill_rate_per_hour = NVL(l_bph, bill_rate_per_hour),
         effective_start_date = CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN effective_start_date
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
         effective_end_date   = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN effective_end_date
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
         updated_by         = l_user,
         updated_on         = SYSTIMESTAMP
   WHERE line_id = :line_id AND rate_card_id = :rc_id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Labor line not found"}');
    RETURN;
  END IF;

  -- Cascade: refresh bill_rate_per_hr on every estimation RLS line pinned to this
  -- labor line, then recompute P&L for each affected estimation.
  UPDATE oc_est_rls_line
     SET bill_rate_per_hr = NVL(l_bph, bill_rate_per_hr),
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP
   WHERE rc_labor_line_id = :line_id
     AND is_active        = 'Y';

  FOR v_est IN (
    SELECT DISTINCT rls.estimation_id
      FROM oc_est_rls_line rls
     WHERE rls.rc_labor_line_id = :line_id
       AND rls.is_active        = 'Y'
  ) LOOP
    BEGIN
      pkg_oc_estimation.save_estimation(v_est.estimation_id, l_user);
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END LOOP;

  COMMIT;
  HTP.P('{"status":"updated","billRatePerHour":' || NVL(l_bph,0) || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/labor-lines/:line_id/delete ───────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines/:line_id/delete');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/labor-lines/:line_id/delete', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
DECLARE
  v_ref_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_ref_cnt
    FROM oc_est_rls_line WHERE rc_labor_line_id = :line_id;
  IF v_ref_cnt > 0 THEN
    :status_code := 400;
    HTP.P('{"error":"This labour line is in use by ' || v_ref_cnt ||
          ' estimation resource(s) and cannot be deleted."}');
    RETURN;
  END IF;

  DELETE FROM oc_rc_labor_line WHERE line_id = :line_id AND rate_card_id = :rc_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Labor line not found"}');
  ELSE COMMIT; HTP.P('{"status":"deleted"}'); END IF;
END;
    ]');
  COMMIT;
END;
/


-- ── GET /oc/tm/:rc_id/tm-info ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/tm-info');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/tm-info', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT info_id, rate_card_id,
             scope_of_work, sla_terms, payment_terms,
             notice_period_days, governing_law, notes,
             created_by, created_on
        FROM oc_rc_tm_info
       WHERE rate_card_id = :rc_id
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/tm-info ────────────────────────────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/tm-info', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_id   NUMBER;
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
BEGIN
  SELECT info_id INTO l_id FROM oc_rc_tm_info WHERE rate_card_id = :rc_id;
  UPDATE oc_rc_tm_info
     SET scope_of_work      = JSON_VALUE(l_body,'$.scopeOfWork'),
         sla_terms          = JSON_VALUE(l_body,'$.slaTerms'),
         payment_terms      = JSON_VALUE(l_body,'$.paymentTerms'),
         notice_period_days = TO_NUMBER(JSON_VALUE(l_body,'$.noticePeriodDays')),
         governing_law      = JSON_VALUE(l_body,'$.governingLaw'),
         notes              = JSON_VALUE(l_body,'$.notes'),
         updated_by         = l_user,
         updated_on         = SYSTIMESTAMP
   WHERE rate_card_id = :rc_id;
  COMMIT;
  HTP.P('{"status":"updated","infoId":' || l_id || '}');
EXCEPTION WHEN NO_DATA_FOUND THEN
  INSERT INTO oc_rc_tm_info (
    rate_card_id, scope_of_work, sla_terms, payment_terms,
    notice_period_days, governing_law, notes, created_by)
  VALUES (:rc_id,
    JSON_VALUE(l_body,'$.scopeOfWork'), JSON_VALUE(l_body,'$.slaTerms'),
    JSON_VALUE(l_body,'$.paymentTerms'),
    TO_NUMBER(JSON_VALUE(l_body,'$.noticePeriodDays')),
    JSON_VALUE(l_body,'$.governingLaw'), JSON_VALUE(l_body,'$.notes'), l_user)
  RETURNING info_id INTO l_id;
  COMMIT; :status_code := 201;
  HTP.P('{"status":"created","infoId":' || l_id || '}');
WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/tm/:rc_id/cola ────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/cola');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/cola', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT cola_id, rate_card_id, country, cola_pct,
             TO_CHAR(effective_from,'YYYY-MM-DD') AS effective_from,
             TO_CHAR(effective_to,  'YYYY-MM-DD') AS effective_to,
             notes, created_by, created_on
        FROM oc_rc_tm_cola
       WHERE rate_card_id = :rc_id
       ORDER BY country, effective_from
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/cola/create ───────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/cola/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/cola/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_id   NUMBER;
BEGIN
  INSERT INTO oc_rc_tm_cola (
    rate_card_id, country, cola_pct, effective_from, effective_to, notes, created_by)
  VALUES (:rc_id,
    JSON_VALUE(l_body,'$.country'),
    TO_NUMBER(JSON_VALUE(l_body,'$.colaPct')),
    TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveFrom'),1,10),'YYYY-MM-DD'),
    CASE WHEN JSON_VALUE(l_body,'$.effectiveTo') IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveTo'),1,10),'YYYY-MM-DD') END,
    JSON_VALUE(l_body,'$.notes'),
    JSON_VALUE(l_body,'$.createdBy'))
  RETURNING cola_id INTO l_id;
  COMMIT; :status_code := 201;
  HTP.P('{"colaId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/cola/:cola_id/delete ──────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/cola/:cola_id/delete');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/cola/:cola_id/delete', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
BEGIN
  DELETE FROM oc_rc_tm_cola WHERE cola_id = :cola_id AND rate_card_id = :rc_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"COLA entry not found"}');
  ELSE COMMIT; HTP.P('{"status":"deleted"}'); END IF;
END;
    ]');
  COMMIT;
END;
/


-- ── GET /oc/tm/:rc_id/discounts ──────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.tm', p_pattern => ':rc_id/discounts');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.tm', p_pattern => ':rc_id/discounts', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT discount_id, rate_card_id, slab_no,
             hours_from, hours_to, discount_pct,
             created_by, created_on
        FROM oc_rc_tm_discount
       WHERE rate_card_id = :rc_id
       ORDER BY slab_no
    ]');
  COMMIT;
END;
/

-- ── POST /oc/tm/:rc_id/discounts  (replace all slabs) ────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.tm', p_pattern => ':rc_id/discounts', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
BEGIN
  DELETE FROM oc_rc_tm_discount WHERE rate_card_id = :rc_id;

  INSERT INTO oc_rc_tm_discount (rate_card_id, slab_no, hours_from, hours_to, discount_pct, created_by, created_on)
  SELECT :rc_id, s.slab_no, s.hours_from, s.hours_to, s.discount_pct, l_user, SYSTIMESTAMP
    FROM JSON_TABLE(l_body,'$.slabs[*]' COLUMNS (
         slab_no      NUMBER PATH '$.slabNo',
         hours_from   NUMBER PATH '$.hoursFrom',
         hours_to     NUMBER PATH '$.hoursTo',
         discount_pct NUMBER PATH '$.discountPct')) s;

  COMMIT;
  HTP.P('{"status":"saved","count":' || SQL%ROWCOUNT || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> models/tm/05_ords.sql complete.
