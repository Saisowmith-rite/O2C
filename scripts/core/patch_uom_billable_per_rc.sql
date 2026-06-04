--==============================================================
-- core/patch_uom_billable_per_rc.sql
-- O2C Platform — Per-RC UOM Billable Hours
--
-- Problem: oc_billable_hours is a global master table shared
-- across all rate cards. UOM Billable Hours must be per RC.
--
-- Changes:
--   1. Create oc_rc_uom_billable (rate_card_id + country scope)
--   2. Patch GET  /oc/ratecards/:id/billable-hours
--   3. Patch POST /oc/ratecards/:id/billable-hours
--
-- Idempotent. Run once against the target schema.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON


PROMPT ============================================================
PROMPT [1/3] Create oc_rc_uom_billable
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_uom_billable (
      UOM_BILLABLE_ID  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID     NUMBER           NOT NULL,
      COUNTRY          VARCHAR2(50 CHAR) NOT NULL,
      BILLABLE_HOURS   NUMBER(10,4)     NOT NULL,
      CREATED_BY       VARCHAR2(100)    NOT NULL,
      CREATED_ON       TIMESTAMP        DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY       VARCHAR2(100),
      UPDATED_ON       TIMESTAMP,
      CONSTRAINT fk_oc_rub_hdr        FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT uk_oc_rub_rc_country UNIQUE (rate_card_id, country),
      CONSTRAINT chk_oc_rub_hours     CHECK (billable_hours > 0)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rub_rc ON oc_rc_uom_billable(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_uom_billable.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_uom_billable already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] Patch GET /oc/ratecards/:id/billable-hours
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DELETE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/billable-hours');
  EXCEPTION WHEN OTHERS THEN NULL;
  END;

  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/billable-hours');

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/billable-hours',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country, billable_hours
        FROM oc_rc_uom_billable
       WHERE rate_card_id = :id
       ORDER BY country
    ]');

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Patched GET :id/billable-hours.');
END;
/


PROMPT ============================================================
PROMPT [3/3] Patch POST /oc/ratecards/:id/billable-hours
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/billable-hours',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body VARCHAR2(32767) := :body_text;
  l_user VARCHAR2(100)  := NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER');
BEGIN
  DELETE FROM oc_rc_uom_billable WHERE rate_card_id = :id;

  INSERT INTO oc_rc_uom_billable (rate_card_id, country, billable_hours, created_by)
  SELECT :id, j.country, j.billable_hours, l_user
    FROM JSON_TABLE(l_body, '$.entries[*]' COLUMNS (
      country        VARCHAR2(50) PATH '$.country',
      billable_hours NUMBER       PATH '$.billableHours'
    )) j
   WHERE j.country IS NOT NULL AND j.billable_hours > 0;

  COMMIT;
  HTP.P('{"status":"ok"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Patched POST :id/billable-hours.');
END;
/

COMMIT;

PROMPT >> patch_uom_billable_per_rc.sql complete.
