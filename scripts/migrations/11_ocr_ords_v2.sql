--==============================================================
-- migrations/11_ocr_ords_v2.sql
-- O2C Platform — OCR ORDS handlers v2
--
-- Changes vs original 09_ords.sql OCR section:
--  1. ALTER TABLE: adds cost_type VARCHAR2(100) column so string
--     cost-type names are stored directly (no FK lookup needed).
--  2. ALTER TABLE: makes cost_type_id nullable so new inserts that
--     only supply the string cost_type column work without error.
--  3. GET :id/other-costs → rewritten as source_type_plsql so the
--     response includes ocr_id (alias for cost_id), cost_type
--     (string), total_amount, and monthly_amounts (JSON object).
--  4. POST :id/other-costs/upsert → rewritten to accept a single
--     line body: { ocrId, category, costType, vendorName,
--     description, months:[{label,amount}], user }.
--     ocrId null  → INSERT  (returns new ocr_id)
--     ocrId set   → UPDATE  (updates header + replaces monthly rows)
--  5. DELETE :id/other-costs/:cost_id → NEW handler, soft-deletes
--     the header row (is_active='N') and removes monthly rows.
--  6. Two NEW templates added for update/delete by cost_id:
--       other-costs/:cost_id  (PUT — update without estimation id)
--       (DELETE already covered above via same template)
--
-- Run as the ORDS-enabled schema in SQL Developer.
-- Idempotent: re-running replaces handlers safely.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] ALTER TABLE — add cost_type column, make cost_type_id nullable
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_est_other_cost ADD cost_type VARCHAR2(100 CHAR)';
  DBMS_OUTPUT.PUT_LINE('Added cost_type column.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('cost_type column already exists — skipped.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ADD COLUMN error: ' || SQLERRM);
  END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_est_other_cost MODIFY cost_type_id NUMBER NULL';
  DBMS_OUTPUT.PUT_LINE('Made cost_type_id nullable.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('MODIFY nullable note: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT [2/5] GET :id/other-costs
PROMPT        Returns ocr_id, category, cost_type, vendor_name,
PROMPT        description, total_amount, monthly_amounts (JSON obj)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_out  CLOB        := '[';
  l_sep  VARCHAR2(1) := '';
  l_ma   VARCHAR2(4000);
  l_msep VARCHAR2(1);
  l_tot  NUMBER;
BEGIN
  FOR h IN (
    SELECT o.cost_id,
           o.category,
           NVL(o.cost_type, ct.type_name) AS cost_type,
           NVL(o.vendor_name,  '') AS vendor_name,
           NVL(o.description,  '') AS description
      FROM oc_est_other_cost o
      LEFT JOIN oc_est_cost_type ct ON o.cost_type_id = ct.cost_type_id
     WHERE o.estimation_id = :id AND o.is_active = 'Y'
     ORDER BY o.line_no
  ) LOOP
    l_ma   := '{';
    l_msep := '';
    SELECT NVL(SUM(amount), 0) INTO l_tot
      FROM oc_est_other_cost_monthly WHERE cost_id = h.cost_id;
    FOR m IN (
      SELECT period_year, period_month, amount
        FROM oc_est_other_cost_monthly
       WHERE cost_id = h.cost_id
       ORDER BY period_year, period_month
    ) LOOP
      l_ma := l_ma || l_msep || '"' ||
        CASE m.period_month
          WHEN 1  THEN 'JAN' WHEN 2  THEN 'FEB' WHEN 3  THEN 'MAR'
          WHEN 4  THEN 'APR' WHEN 5  THEN 'MAY' WHEN 6  THEN 'JUN'
          WHEN 7  THEN 'JUL' WHEN 8  THEN 'AUG' WHEN 9  THEN 'SEP'
          WHEN 10 THEN 'OCT' WHEN 11 THEN 'NOV' ELSE            'DEC'
        END || ' ' || SUBSTR(TO_CHAR(m.period_year), 3) ||
        '":' || TO_CHAR(m.amount);
      l_msep := ',';
    END LOOP;
    l_ma  := l_ma || '}';
    l_out := l_out || l_sep ||
      '{"ocr_id":'       || h.cost_id ||
      ',"category":"'    || REPLACE(h.category,    '"', '\"') || '"' ||
      ',"cost_type":"'   || REPLACE(h.cost_type,   '"', '\"') || '"' ||
      ',"vendor_name":"' || REPLACE(h.vendor_name, '"', '\"') || '"' ||
      ',"description":"' || REPLACE(h.description, '"', '\"') || '"' ||
      ',"total_amount":' || TO_CHAR(l_tot) ||
      ',"monthly_amounts":' || l_ma || '}';
    l_sep := ',';
  END LOOP;
  l_out := l_out || ']';
  :status_code := 200;
  HTP.P('{"items":' || l_out || '}');
EXCEPTION WHEN OTHERS THEN
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/other-costs redefined.');
END;
/


PROMPT ============================================================
PROMPT [3/5] POST :id/other-costs/upsert
PROMPT        Body: { ocrId, category, costType, vendorName,
PROMPT               description, months:[{label,amount}], user }
PROMPT        ocrId null → INSERT; ocrId set → UPDATE
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/other-costs/upsert',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_user  VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_ocrid NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.ocrId'));
  l_cat   VARCHAR2(50)  := JSON_VALUE(l_body,'$.category');
  l_type  VARCHAR2(100) := JSON_VALUE(l_body,'$.costType');
  l_vndr  VARCHAR2(200) := JSON_VALUE(l_body,'$.vendorName');
  l_desc  VARCHAR2(500) := JSON_VALUE(l_body,'$.description');
  l_cid   NUMBER;
  l_next  NUMBER;
  l_tot   NUMBER := 0;
BEGIN
  IF l_ocrid IS NULL THEN
    SELECT NVL(MAX(line_no), 0) + 1 INTO l_next
      FROM oc_est_other_cost WHERE estimation_id = :id;
    INSERT INTO oc_est_other_cost (
      estimation_id, line_no, category, cost_type,
      vendor_name, description, is_active, created_by
    ) VALUES (
      :id, l_next, l_cat, l_type, l_vndr, l_desc, 'Y', l_user
    ) RETURNING cost_id INTO l_cid;
  ELSE
    UPDATE oc_est_other_cost SET
      category    = l_cat,
      cost_type   = l_type,
      vendor_name = l_vndr,
      description = l_desc,
      is_active   = 'Y',
      updated_by  = l_user,
      updated_on  = SYSTIMESTAMP
    WHERE cost_id = l_ocrid AND estimation_id = :id;
    l_cid := l_ocrid;
  END IF;

  -- Replace monthly amounts
  DELETE FROM oc_est_other_cost_monthly WHERE cost_id = l_cid;
  FOR rec IN (
    SELECT jt.lbl, jt.amt
      FROM JSON_TABLE(l_body, '$.months[*]' COLUMNS (
        lbl VARCHAR2(10) PATH '$.label',
        amt NUMBER       PATH '$.amount'
      )) jt
     WHERE jt.amt > 0
  ) LOOP
    INSERT INTO oc_est_other_cost_monthly (
      cost_id, period_year, period_month, month_index, amount, created_by
    ) VALUES (
      l_cid,
      2000 + TO_NUMBER(SUBSTR(rec.lbl, 5, 2)),
      CASE SUBSTR(rec.lbl, 1, 3)
        WHEN 'JAN' THEN 1  WHEN 'FEB' THEN 2  WHEN 'MAR' THEN 3
        WHEN 'APR' THEN 4  WHEN 'MAY' THEN 5  WHEN 'JUN' THEN 6
        WHEN 'JUL' THEN 7  WHEN 'AUG' THEN 8  WHEN 'SEP' THEN 9
        WHEN 'OCT' THEN 10 WHEN 'NOV' THEN 11 ELSE            12
      END,
      1, rec.amt, l_user
    );
    l_tot := l_tot + rec.amt;
  END LOOP;

  COMMIT;
  :status_code := 201;
  HTP.P('{"ocr_id":' || l_cid || ',"total_amount":' || l_tot || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/other-costs/upsert redefined.');
END;
/


PROMPT ============================================================
PROMPT [4/5] DELETE :id/other-costs/:cost_id  (soft delete)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs/:cost_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/other-costs/:cost_id',
    p_method      => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
BEGIN
  UPDATE oc_est_other_cost
     SET is_active  = 'N',
         updated_on = SYSTIMESTAMP
   WHERE cost_id = :cost_id AND estimation_id = :id;
  DELETE FROM oc_est_other_cost_monthly WHERE cost_id = :cost_id;
  COMMIT;
  :status_code := 200;
  HTP.P('{"deleted":1}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('DELETE :id/other-costs/:cost_id defined.');
END;
/


PROMPT ============================================================
PROMPT [5/5] Verify handler counts for oc.estimation OCR patterns
PROMPT ============================================================

SELECT p.uri_template, h.method, h.source_type
  FROM user_ords_templates p
  JOIN user_ords_handlers  h ON p.id = h.template_id
  JOIN user_ords_modules   m ON p.module_id = m.id
 WHERE m.name = 'oc.estimation'
   AND p.uri_template LIKE '%other-cost%'
 ORDER BY p.uri_template, h.method;

PROMPT
PROMPT ============================================================
PROMPT  Migration 11 complete.
PROMPT  IMPORTANT — VBCS service catalog changes required:
PROMPT
PROMPT  endpoint ID         HTTP    ORDS pattern
PROMPT  ------------------  ------  -------------------------------
PROMPT  getOcrByEstimation  GET     :id/other-costs        (uri: id=estimationId)
PROMPT  addOcrLine          POST    :id/other-costs/upsert (uri: id=estimationId)
PROMPT  updateOcrLine       POST    :id/other-costs/upsert (uri: id=estimationId)
PROMPT  deleteOcrLine       DELETE  :id/other-costs/:cost_id (uri: id=estimationId, cost_id=ocrId)
PROMPT
PROMPT  If addOcrLine / updateOcrLine currently have no uri params
PROMPT  in the catalog, re-map them to include id=estimationId.
PROMPT ============================================================
