-- ================================================================
-- scripts/migrations/07_fix_ocr_handlers.sql
-- O2C Platform — Fix Other Cost / Revenue ORDS handlers
--
-- Problems fixed:
--   1. GET  :id/other-costs  — now returns total_amount + monthly_amounts JSON
--   2. POST :id/other-costs/upsert — now accepts {ocrId, category, costType,
--        vendorName, description, months:[{label,amount}], user} (single object,
--        not a lines array); looks up cost_type_id by name; auto-generates
--        line_no; saves monthly amounts inline in one call
--   3. DELETE :id/other-costs/:cost_id — was missing; now added (soft-delete)
--
-- Run on UAT ORDS schema (O2C_UAT) as DBA or ORDS admin.
-- Safe to re-run (handlers are replaced idempotently).
-- ================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] Redefine GET /oc/estimations/:id/other-costs
PROMPT         — adds total_amount and monthly_amounts to each row
PROMPT ============================================================

BEGIN
  ORDS.DELETE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs',
    p_method      => 'GET'
  );
  COMMIT;
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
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
           NVL(o.category,    '')  AS category,
           NVL(ct.type_name,  '')  AS cost_type,
           NVL(o.vendor_name, '')  AS vendor_name,
           NVL(o.description, '')  AS description,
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
  DBMS_OUTPUT.PUT_LINE('GET :id/other-costs redefined.');
END;
/


PROMPT ============================================================
PROMPT [2/3] Redefine POST /oc/estimations/:id/other-costs/upsert
PROMPT         — accepts single {ocrId,category,costType,months} object
PROMPT ============================================================

BEGIN
  ORDS.DELETE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs/upsert',
    p_method      => 'POST'
  );
  COMMIT;
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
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
  -- Resolve cost_type_id from name; auto-create entry if not seeded
  BEGIN
    SELECT cost_type_id INTO l_type_id FROM oc_est_cost_type
     WHERE category = l_category AND type_name = l_ctype AND ROWNUM = 1;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    INSERT INTO oc_est_cost_type (category, type_name, status, created_by)
    VALUES (l_category, l_ctype, 'Active', l_user)
    RETURNING cost_type_id INTO l_type_id;
  END;

  IF l_ocr_id IS NULL THEN
    -- INSERT: generate next line_no for this estimation
    SELECT NVL(MAX(line_no), 0) + 1 INTO l_line_no
      FROM oc_est_other_cost WHERE estimation_id = :id;
    INSERT INTO oc_est_other_cost
      (estimation_id, line_no, category, cost_type_id, vendor_name, description, created_by)
    VALUES (:id, l_line_no, l_category, l_type_id, l_vendor, l_desc, l_user)
    RETURNING cost_id INTO l_cost_id;
  ELSE
    -- UPDATE existing record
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

  -- Save monthly amounts: months:[{label:"JAN 26", amount:500}, ...]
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
          amount      = NVL(m.amount, 0),
          month_index = m.idx - 1,
          updated_by  = l_user,
          updated_on  = SYSTIMESTAMP
        WHEN NOT MATCHED THEN INSERT
          (cost_id, period_year, period_month, month_index, amount, created_by)
        VALUES
          (l_cost_id, l_year, l_month, m.idx - 1, NVL(m.amount, 0), l_user);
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
  DBMS_OUTPUT.PUT_LINE('POST :id/other-costs/upsert redefined.');
END;
/


PROMPT ============================================================
PROMPT [3/3] Add DELETE /oc/estimations/:id/other-costs/:cost_id
PROMPT         — was missing; soft-deletes by cost_id
PROMPT ============================================================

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
  UPDATE oc_est_other_cost
     SET is_active   = 'N',
         updated_on  = SYSTIMESTAMP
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
  DBMS_OUTPUT.PUT_LINE('DELETE :id/other-costs/:cost_id defined.');
END;
/

PROMPT >> 07_fix_ocr_handlers.sql complete.
PROMPT >> Run next: verify OCR page Add Line + Save works in VBCS.
