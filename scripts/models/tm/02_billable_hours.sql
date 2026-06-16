--==============================================================
-- models/tm/02_billable_hours.sql
-- O2C Platform — Billable Hours Config
--
-- Creates: OC_BILLABLE_HOURS
--   Global config: how many hours each UOM unit represents
--   per country. Used to compute BILL_RATE_PER_HOUR from
--   UOM_BILL_RATE: BILL_RATE_PER_HOUR = UOM_BILL_RATE / billable_hours.
--
-- Seed: standard values for India, USA, UK, Germany, Australia.
-- Idempotent.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] OC_BILLABLE_HOURS
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_billable_hours (
      BH_ID          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      COUNTRY        VARCHAR2(50 CHAR)  NOT NULL,
      UOM            VARCHAR2(30 CHAR)  NOT NULL,
      BILLABLE_HOURS NUMBER(8,4)        NOT NULL,
      EFFECTIVE_FROM DATE               DEFAULT DATE '2020-01-01' NOT NULL,
      EFFECTIVE_TO   DATE,
      STATUS         VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY     VARCHAR2(100)      NOT NULL,
      CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY     VARCHAR2(100),
      UPDATED_ON     TIMESTAMP,
      CONSTRAINT fk_oc_bh_country  FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT chk_oc_bh_uom    CHECK (uom IN
        ('Hourly','Daily','Weekly','Fortnightly','Monthly','Yearly')),
      CONSTRAINT chk_oc_bh_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT chk_oc_bh_hours  CHECK (billable_hours > 0),
      CONSTRAINT uk_oc_bh         UNIQUE (country, uom, effective_from)
    )]';
  DBMS_OUTPUT.PUT_LINE('Created oc_billable_hours.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_billable_hours already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/2] Seed billable hours
PROMPT ============================================================

-- Standard working hours by country and UOM.
-- Hourly = 1 by definition.
-- Daily / Weekly / Monthly vary by country labour law.
DECLARE
  PROCEDURE seed(p_country VARCHAR2, p_uom VARCHAR2, p_hours NUMBER) IS
    l_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO l_cnt
      FROM oc_billable_hours
     WHERE country = p_country AND uom = p_uom
       AND effective_from = DATE '2020-01-01';
    IF l_cnt = 0 THEN
      INSERT INTO oc_billable_hours
        (country, uom, billable_hours, effective_from, status, created_by)
      VALUES (p_country, p_uom, p_hours, DATE '2020-01-01', 'Active', 'SEED');
    END IF;
  END;
BEGIN
  -- India (8h day, 5-day week, 21.67 days/month, 260 days/year)
  seed('India','Hourly',       1);
  seed('India','Daily',        8);
  seed('India','Weekly',      40);
  seed('India','Fortnightly', 80);
  seed('India','Monthly',    173.33);
  seed('India','Yearly',    2080);

  -- USA (8h day, 5-day week, 2080h/year)
  seed('United States','Hourly',       1);
  seed('United States','Daily',        8);
  seed('United States','Weekly',      40);
  seed('United States','Fortnightly', 80);
  seed('United States','Monthly',    173.33);
  seed('United States','Yearly',    2080);

  -- UK (7.5h day, 37.5h week)
  seed('United Kingdom','Hourly',       1);
  seed('United Kingdom','Daily',        7.5);
  seed('United Kingdom','Weekly',      37.5);
  seed('United Kingdom','Fortnightly', 75);
  seed('United Kingdom','Monthly',    162.5);
  seed('United Kingdom','Yearly',    1950);

  -- Germany (8h day, 40h week, 220 working days/year)
  seed('Germany','Hourly',       1);
  seed('Germany','Daily',        8);
  seed('Germany','Weekly',      40);
  seed('Germany','Fortnightly', 80);
  seed('Germany','Monthly',    173.33);
  seed('Germany','Yearly',    1760);

  -- Australia (7.6h day, 38h week)
  seed('Australia','Hourly',       1);
  seed('Australia','Daily',        7.6);
  seed('Australia','Weekly',      38);
  seed('Australia','Fortnightly', 76);
  seed('Australia','Monthly',    164.67);
  seed('Australia','Yearly',    1976);
END;
/

COMMIT;

PROMPT >> models/tm/02_billable_hours.sql complete.
