--==============================================================
-- models/volume/03_additional_info.sql
-- O2C Platform — Rate Card Additional Info Table
--
-- Creates:
--   OC_RC_ADDITIONAL_INFO — one row per rate card; stores the
--   full additional-info payload as JSON (flat discount, volume
--   discount slabs, capped hours, COLA, billing cap, overtime
--   and shift flags).  Works for both Volume and T&M cards.
--
-- Idempotent. Depends on: core/02_rate_card_header.sql.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] OC_RC_ADDITIONAL_INFO
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_additional_info (
      INFO_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER NOT NULL,
      INFO_JSON     CLOB,
      CREATED_BY    VARCHAR2(100) NOT NULL,
      CREATED_ON    TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_rcai_rc FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT uk_oc_rcai_rc UNIQUE (rate_card_id)
    )]';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_rcai_rc ON oc_rc_additional_info(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_additional_info.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_additional_info already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/volume/03_additional_info.sql complete.
