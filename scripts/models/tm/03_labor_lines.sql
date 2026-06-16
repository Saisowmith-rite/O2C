--==============================================================
-- models/tm/03_labor_lines.sql
-- O2C Platform — T&M Labor Line Table (redesigned)
--
-- Replaces legacy oc_rc_labor_line (item_id + country + rate).
-- New design: role-catalogue-based, UOM-aware, per-hour rate.
--
-- Creates: OC_RC_LABOR_LINE
--   One row per role per country per RC.
--   BILL_RATE_PER_HOUR = UOM_BILL_RATE / billable_hours(country, uom).
--
-- Idempotent. Depends on: core/02, models/tm/01, models/tm/02.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] OC_RC_LABOR_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_labor_line (
      LINE_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID         NUMBER             NOT NULL,
      LINE_NO              NUMBER             NOT NULL,
      ROLE_CATALOGUE_ID    NUMBER             NOT NULL,
      ROLE_NAME            VARCHAR2(200 CHAR) NOT NULL,
      BAND_GRADE           VARCHAR2(100 CHAR),
      COUNTRY              VARCHAR2(50  CHAR) NOT NULL,
      UOM                  VARCHAR2(30  CHAR) NOT NULL,
      UOM_BILL_RATE        NUMBER(18,4)       NOT NULL,
      BILL_RATE_PER_HOUR   NUMBER(18,4),
      EFFECTIVE_START_DATE DATE,
      EFFECTIVE_END_DATE   DATE,
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT fk_oc_lbl_hdr     FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_lbl_role    FOREIGN KEY (role_catalogue_id)
        REFERENCES oc_role_catalogue(role_id),
      CONSTRAINT fk_oc_lbl_country FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT chk_oc_lbl_uom    CHECK (uom IN
        ('Hourly','Daily','Weekly','Fortnightly','Monthly','Yearly')),
      CONSTRAINT chk_oc_lbl_rate   CHECK (uom_bill_rate > 0)
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_lbl_lineno ON oc_rc_labor_line(rate_card_id, line_no)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_lbl_role ON oc_rc_labor_line(role_catalogue_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_labor_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_labor_line already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/tm/03_labor_lines.sql complete.
