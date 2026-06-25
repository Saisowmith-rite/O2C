--==============================================================
-- accrual/03_client_calendar.sql
-- O2C Platform — Revenue Accrual: OC_CLIENT_CALENDAR
--
-- Working / non-working days per client + location, used to
-- compute working days for capacity hours and timesheet checks.
-- Opportunity (when needed) is referenced through the project,
-- not stored as text here.
--
-- BRD Reference: Table 3 — Client Calendar
-- Idempotent. Depends on: core master tables (oc_customer, oc_country)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_CLIENT_CALENDAR — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_client_calendar (
      CALENDAR_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CUSTOMER_ID    NUMBER             NOT NULL,
      OPPORTUNITY_ID NUMBER,
      COUNTRY_ID     NUMBER             NOT NULL,
      CAL_MONTH      NUMBER(2)          NOT NULL,
      CAL_YEAR       NUMBER(4)          NOT NULL,
      CAL_DATE       DATE               NOT NULL,
      DAY_OF_WEEK    VARCHAR2(10 CHAR),
      IS_WORKDAY     CHAR(1)            NOT NULL,
      DESCRIPTION    VARCHAR2(200 CHAR),
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY     VARCHAR2(100),
      UPDATED_ON     TIMESTAMP,
      CONSTRAINT chk_oc_cal_workday CHECK (is_workday IN ('Y','N')),
      CONSTRAINT chk_oc_cal_month   CHECK (cal_month BETWEEN 1 AND 12),
      CONSTRAINT uk_oc_cal_date     UNIQUE (customer_id, country_id, cal_date),
      CONSTRAINT fk_oc_cal_cust     FOREIGN KEY (customer_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_cal_country  FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id),
      CONSTRAINT fk_oc_cal_opp      FOREIGN KEY (opportunity_id)
        REFERENCES oc_opportunities_master(opportunity_id)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_CLIENT_CALENDAR created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_CLIENT_CALENDAR already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/3] OC_CLIENT_CALENDAR — indexes
PROMPT ============================================================

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cal_cust ON oc_client_calendar(customer_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cal_ym ON oc_client_calendar(cal_year, cal_month)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [3/3] OC_CLIENT_CALENDAR — trigger
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_cal_audit
BEFORE INSERT OR UPDATE ON oc_client_calendar
FOR EACH ROW
BEGIN
  IF :NEW.day_of_week IS NULL AND :NEW.cal_date IS NOT NULL THEN
    :NEW.day_of_week := RTRIM(TO_CHAR(:NEW.cal_date, 'Day', 'NLS_DATE_LANGUAGE=ENGLISH'));
  END IF;
  IF INSERTING THEN
    :NEW.created_on := NVL(:NEW.created_on, SYSTIMESTAMP);
  ELSE
    :NEW.updated_on := SYSTIMESTAMP;
    :NEW.created_on := :OLD.created_on;
    :NEW.created_by := :OLD.created_by;
  END IF;
END;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/03_client_calendar complete.
PROMPT ============================================================
