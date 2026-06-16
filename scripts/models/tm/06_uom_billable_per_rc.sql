--==============================================================
-- models/tm/06_uom_billable_per_rc.sql
-- O2C Platform — Per-RC UOM Billable Hours
--
-- Creates: OC_RC_UOM_BILLABLE
--   One row per (rate_card_id, country).
--   Stores the billable hours for the UOM declared on the
--   parent rate card header (oc_rate_card.uom).
--   Used by the T&M calc engine to convert UOM bill rates
--   into a per-hour equivalent.
--
-- Assumption: all labor lines on a T&M rate card share the
--   same UOM as the rate card header. Mixed-UOM rate cards
--   are treated as invalid business data (deferred to a
--   future data-model trench if required).
--
-- Idempotent. Depends on: core/01_master_tables (oc_country),
--                         core/02_rate_card_header (oc_rate_card)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] OC_RC_UOM_BILLABLE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_uom_billable (
      UOM_BILLABLE_ID  NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID     NUMBER            NOT NULL,
      COUNTRY          VARCHAR2(50 CHAR) NOT NULL,
      BILLABLE_HOURS   NUMBER(10,4)      NOT NULL,
      CREATED_BY       VARCHAR2(100)     NOT NULL,
      CREATED_ON       TIMESTAMP         DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY       VARCHAR2(100),
      UPDATED_ON       TIMESTAMP,
      CONSTRAINT fk_oc_rub_hdr        FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_rub_country    FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT uk_oc_rub_rc_country UNIQUE (rate_card_id, country),
      CONSTRAINT chk_oc_rub_hours     CHECK (billable_hours > 0)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rub_rc ON oc_rc_uom_billable(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_uom_billable.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_uom_billable already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/tm/06_uom_billable_per_rc.sql complete.
PROMPT >> Table: OC_RC_UOM_BILLABLE
PROMPT >> ORDS endpoints (/oc/ratecards/:id/billable-hours) defined in models/volume/02_ords.sql
