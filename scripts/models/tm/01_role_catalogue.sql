--==============================================================
-- models/tm/01_role_catalogue.sql
-- O2C Platform — T&M Role Catalogue
--
-- Creates: OC_ROLE_CATALOGUE
--   Client-specific role definitions used on T&M rate cards.
--   Stores role name and band/grade — no country, no pricing.
--   Pricing (UOM + bill rate) lives on OC_RC_LABOR_LINE.
--
-- Idempotent. Depends on: core/01_master_tables (OC_CUSTOMER).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] OC_ROLE_CATALOGUE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_role_catalogue (
      ROLE_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      CUSTOMER_ID  NUMBER             NOT NULL,
      ROLE_NAME    VARCHAR2(200 CHAR) NOT NULL,
      BAND_GRADE   VARCHAR2(100 CHAR),
      COUNTRY      VARCHAR2(50  CHAR),
      SKILL_TAGS   VARCHAR2(500 CHAR),
      DESCRIPTION  VARCHAR2(1000 CHAR),
      STATUS       VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY   VARCHAR2(100)      NOT NULL,
      CREATED_ON   TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY   VARCHAR2(100),
      UPDATED_ON   TIMESTAMP,
      CONSTRAINT fk_oc_rc_cust      FOREIGN KEY (customer_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_rcat_country FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT chk_oc_rcat_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_rc_role      UNIQUE (customer_id, role_name, band_grade)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_cust ON oc_role_catalogue(customer_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_role_catalogue.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_role_catalogue already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/tm/01_role_catalogue.sql complete.
