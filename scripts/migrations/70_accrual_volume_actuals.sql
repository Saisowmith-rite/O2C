--==============================================================
-- migrations/70_accrual_volume_actuals.sql
-- O2C Platform — Revenue Accrual: persist per-line ACTUAL VOLUME
--
-- On the Accrual Detail → Volume Revenue tab the PM enters the actual volume
-- per rate-card line for the month. Until now that entry was preview-only —
-- Save Draft never stored it, and reloading reset each line back to the
-- monthly estimate. This adds durable storage + endpoints so the entered
-- actuals (and the previewed actual revenue) survive Save Draft / reload.
--
--   Table  oc_accrual_vol_actual   (accrual_id + rate_card_line_id unique)
--   GET    oc/accrual/accruals/:id/vol-actuals   -> saved actuals for an accrual
--   POST   oc/accrual/accruals/:id/vol-actuals   -> bulk upsert
--            body: { items:[{ rateCardLineId, itemName, actualVolume,
--                             actualRevenue, estimatedVolume, estimatedRevenue }],
--                    updatedBy }
--            -> {"status":"ok","count":N}
--
-- Idempotent. Depends on: accrual/05_accrual (oc_accrual_header),
--   accrual ORDS module (oc.accrual).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_ACCRUAL_VOL_ACTUAL — table + index + audit trigger
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_accrual_vol_actual (
      VOL_ACTUAL_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ACCRUAL_ID        NUMBER            NOT NULL,
      RATE_CARD_LINE_ID NUMBER            NOT NULL,
      ITEM_NAME         VARCHAR2(200 CHAR),
      ACTUAL_VOLUME     NUMBER(18,4)      DEFAULT 0 NOT NULL,
      ACTUAL_REVENUE    NUMBER(18,2)      DEFAULT 0 NOT NULL,
      ESTIMATED_VOLUME  NUMBER(18,4),
      ESTIMATED_REVENUE NUMBER(18,2),
      CREATED_BY        VARCHAR2(100)     NOT NULL,
      CREATED_ON        TIMESTAMP         DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY        VARCHAR2(100),
      UPDATED_ON        TIMESTAMP,
      CONSTRAINT uk_oc_ava_line UNIQUE (accrual_id, rate_card_line_id),
      CONSTRAINT fk_oc_ava_accr FOREIGN KEY (accrual_id)
        REFERENCES oc_accrual_header(accrual_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_VOL_ACTUAL created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_ACCRUAL_VOL_ACTUAL already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_ava_accrual ON oc_accrual_vol_actual(accrual_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

CREATE OR REPLACE TRIGGER trg_oc_ava_audit
BEFORE INSERT OR UPDATE ON oc_accrual_vol_actual
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    :NEW.created_on := NVL(:NEW.created_on, SYSTIMESTAMP);
  ELSE
    :NEW.updated_on := SYSTIMESTAMP;
    :NEW.created_on := :OLD.created_on;
    :NEW.created_by := :OLD.created_by;
  END IF;
END;
/

PROMPT ============================================================
PROMPT [2/3] GET accruals/:id/vol-actuals
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/vol-actuals');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/vol-actuals', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT rate_card_line_id, item_name, actual_volume, actual_revenue,
             estimated_volume, estimated_revenue
        FROM oc_accrual_vol_actual
       WHERE accrual_id = :id
       ORDER BY rate_card_line_id
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET accruals/:id/vol-actuals defined.');
END;
/

PROMPT ============================================================
PROMPT [3/3] POST accruals/:id/vol-actuals (bulk upsert)
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/vol-actuals');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/vol-actuals', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_actor VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.updatedBy'), 'SYSTEM');
  l_cnt   PLS_INTEGER   := 0;
BEGIN
  MERGE INTO oc_accrual_vol_actual t
  USING (
    SELECT :id AS aid, j.rate_card_line_id, j.item_name, j.actual_volume,
           j.actual_revenue, j.estimated_volume, j.estimated_revenue
      FROM JSON_TABLE(l_body, '$.items[*]' COLUMNS (
             rate_card_line_id NUMBER         PATH '$.rateCardLineId',
             item_name         VARCHAR2(200)  PATH '$.itemName',
             actual_volume     NUMBER         PATH '$.actualVolume',
             actual_revenue    NUMBER         PATH '$.actualRevenue',
             estimated_volume  NUMBER         PATH '$.estimatedVolume',
             estimated_revenue NUMBER         PATH '$.estimatedRevenue')) j
     WHERE j.rate_card_line_id IS NOT NULL
  ) s
  ON (t.accrual_id = s.aid AND t.rate_card_line_id = s.rate_card_line_id)
  WHEN MATCHED THEN UPDATE SET
    item_name         = s.item_name,
    actual_volume     = NVL(s.actual_volume, 0),
    actual_revenue    = NVL(s.actual_revenue, 0),
    estimated_volume  = s.estimated_volume,
    estimated_revenue = s.estimated_revenue,
    updated_by        = l_actor
  WHEN NOT MATCHED THEN INSERT
    (accrual_id, rate_card_line_id, item_name, actual_volume, actual_revenue,
     estimated_volume, estimated_revenue, created_by)
  VALUES
    (s.aid, s.rate_card_line_id, s.item_name, NVL(s.actual_volume, 0),
     NVL(s.actual_revenue, 0), s.estimated_volume, s.estimated_revenue, l_actor);
  l_cnt := SQL%ROWCOUNT;
  COMMIT;
  :status_code := 200;
  HTP.P('{"status":"ok","count":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM, '"', '\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST accruals/:id/vol-actuals defined.');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/70_accrual_volume_actuals complete.
PROMPT ============================================================
