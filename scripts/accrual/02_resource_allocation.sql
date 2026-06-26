--==============================================================
-- accrual/02_resource_allocation.sql
-- O2C Platform — Revenue Accrual: OC_RESOURCE_ALLOCATION
--
-- One row per employee allocated to one project for a date range
-- with billing attributes. Maps to BRD Table 2 (Resource Allocation).
--
-- BRD Reference: Table 2 — Resource Allocation
-- Idempotent. Run as the ORDS-enabled schema.
-- Depends on: accrual/01_extend_project.sql, core master tables,
--             models/estimation/01 (oc_corp_role_master),
--             models/tm/01 (oc_role_catalogue)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] OC_RESOURCE_ALLOCATION — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_resource_allocation (
      ALLOCATION_ID        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RESOURCE_NUMBER      VARCHAR2(40 CHAR)  NOT NULL,
      PROJECT_ID           NUMBER             NOT NULL,
      EMPLOYEE_NAME        VARCHAR2(200 CHAR) NOT NULL,
      EMPLOYEE_ID          VARCHAR2(50 CHAR)  NOT NULL,
      ORG_DESIGNATION      VARCHAR2(120 CHAR),
      CORP_ROLE_ID         NUMBER,
      ROLE_NAME            VARCHAR2(200 CHAR),
      ALLOCATION_START     DATE               NOT NULL,
      ALLOCATION_END       DATE               NOT NULL,
      BILLING_STATUS       VARCHAR2(20)       NOT NULL,
      RESOURCE_TYPE        VARCHAR2(20)       NOT NULL,
      COUNTRY_ID           NUMBER             NOT NULL,
      CLIENT_ROLE_ID       NUMBER,
      CLIENT_ROLE_NAME     VARCHAR2(120 CHAR),
      GRADE                VARCHAR2(50 CHAR),
      SKILL                VARCHAR2(200 CHAR),
      CORP_COST_PER_HR     NUMBER(18,4),
      BILL_RATE_PER_HR     NUMBER(18,4),
      RATE_CURRENCY        VARCHAR2(10 CHAR),
      BILLABLE_HRS_PER_DAY NUMBER(4,2)        DEFAULT 8 NOT NULL,
      ALLOCATION_PCT       NUMBER(5,2)        DEFAULT 100 NOT NULL,
      STATUS               VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT uk_oc_alloc_resnum    UNIQUE (resource_number),
      CONSTRAINT uk_oc_alloc_emp_proj  UNIQUE (project_id, employee_id, allocation_start),
      CONSTRAINT chk_oc_alloc_billing  CHECK (billing_status IN ('Billable','Non-Billable')),
      CONSTRAINT chk_oc_alloc_restype  CHECK (resource_type IN ('Employee','Contractor')),
      CONSTRAINT chk_oc_alloc_status   CHECK (status IN ('Active','Inactive')),
      CONSTRAINT chk_oc_alloc_dates    CHECK (allocation_end >= allocation_start),
      CONSTRAINT chk_oc_alloc_pct      CHECK (allocation_pct BETWEEN 0 AND 100),
      CONSTRAINT fk_oc_alloc_proj      FOREIGN KEY (project_id)
        REFERENCES oc_project(project_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_alloc_country   FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id),
      CONSTRAINT fk_oc_alloc_corprole  FOREIGN KEY (corp_role_id)
        REFERENCES oc_corp_role_master(role_id),
      CONSTRAINT fk_oc_alloc_clientrole FOREIGN KEY (client_role_id)
        REFERENCES oc_role_catalogue(role_id),
      CONSTRAINT fk_oc_alloc_ccy       FOREIGN KEY (rate_currency)
        REFERENCES oc_currency(currency_code)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_RESOURCE_ALLOCATION created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_RESOURCE_ALLOCATION already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/4] OC_RESOURCE_ALLOCATION — indexes
PROMPT ============================================================

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_alloc_proj    ON oc_resource_allocation(project_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_alloc_emp     ON oc_resource_allocation(employee_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_alloc_country ON oc_resource_allocation(country_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [3/4] OC_RESOURCE_ALLOCATION — sequence for RES-NNN
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_alloc_num START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [4/4] OC_RESOURCE_ALLOCATION — triggers
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_alloc_number
BEFORE INSERT ON oc_resource_allocation
FOR EACH ROW
BEGIN
  IF :NEW.resource_number IS NULL THEN
    :NEW.resource_number := 'RES-' || TO_CHAR(seq_oc_alloc_num.NEXTVAL, 'FM000');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_oc_alloc_audit
BEFORE INSERT OR UPDATE ON oc_resource_allocation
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

PROMPT
PROMPT ============================================================
PROMPT accrual/02_resource_allocation complete.
PROMPT ============================================================
