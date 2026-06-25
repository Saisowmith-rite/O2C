--==============================================================
-- accrual/04_timesheet.sql
-- O2C Platform — Revenue Accrual: Timesheet
--
-- OC_TIMESHEET_HEADER  = monthly summary per resource per project.
-- OC_TIMESHEET_LINE    = daily detail (T&M day-level adjustments).
-- TRG_OC_TSH_TOTALS rolls daily lines up to the header.
--
-- BRD Reference: Table 4 — Timesheet
-- Idempotent. Depends on: accrual/01, accrual/02 (oc_resource_allocation)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] OC_TIMESHEET_HEADER — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_timesheet_header (
      TS_HEADER_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      PROJECT_ID         NUMBER             NOT NULL,
      ALLOCATION_ID      NUMBER             NOT NULL,
      EMPLOYEE_ID        VARCHAR2(50 CHAR)  NOT NULL,
      EMPLOYEE_NAME      VARCHAR2(200 CHAR) NOT NULL,
      BILLING_STATUS     VARCHAR2(20)       NOT NULL,
      PERIOD_YEAR        NUMBER(4)          NOT NULL,
      PERIOD_MONTH       NUMBER(2)          NOT NULL,
      WORKING_DAYS       NUMBER(3),
      CAP_TYPE           VARCHAR2(20 CHAR),
      CAP_HOURS          NUMBER(10,2),
      LEAVE_HOURS        NUMBER(10,2)       DEFAULT 0,
      BILLABLE_HOURS     NUMBER(10,2)       DEFAULT 0 NOT NULL,
      NON_BILLABLE_HOURS NUMBER(10,2)       DEFAULT 0 NOT NULL,
      TOTAL_HOURS        NUMBER(10,2)       DEFAULT 0 NOT NULL,
      CLIENT_ROLE        VARCHAR2(120 CHAR),
      BILL_RATE_PER_HR   NUMBER(18,4),
      REVENUE            NUMBER(18,2),
      STATUS             VARCHAR2(20)       DEFAULT 'Draft' NOT NULL,
      CREATED_BY         VARCHAR2(100)      NOT NULL,
      CREATED_ON         TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY         VARCHAR2(100),
      UPDATED_ON         TIMESTAMP,
      CONSTRAINT chk_oc_tsh_status  CHECK (status IN ('Draft','Submitted')),
      CONSTRAINT chk_oc_tsh_month   CHECK (period_month BETWEEN 1 AND 12),
      CONSTRAINT uk_oc_tsh_period   UNIQUE (project_id, allocation_id, period_year, period_month),
      CONSTRAINT fk_oc_tsh_proj     FOREIGN KEY (project_id)
        REFERENCES oc_project(project_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_tsh_alloc    FOREIGN KEY (allocation_id)
        REFERENCES oc_resource_allocation(allocation_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_TIMESHEET_HEADER created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_TIMESHEET_HEADER already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_tsh_proj  ON oc_timesheet_header(project_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_tsh_alloc ON oc_timesheet_header(allocation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

PROMPT ============================================================
PROMPT [2/5] OC_TIMESHEET_LINE — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_timesheet_line (
      TS_LINE_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      TS_HEADER_ID       NUMBER             NOT NULL,
      ENTRY_DATE         DATE               NOT NULL,
      BILLABLE_HOURS     NUMBER(5,2)        DEFAULT 0 NOT NULL,
      NON_BILLABLE_HOURS NUMBER(5,2)        DEFAULT 0 NOT NULL,
      IS_LEAVE           CHAR(1)            DEFAULT 'N' NOT NULL,
      REMARKS            VARCHAR2(500 CHAR),
      CREATED_BY         VARCHAR2(100)      NOT NULL,
      CREATED_ON         TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY         VARCHAR2(100),
      UPDATED_ON         TIMESTAMP,
      CONSTRAINT chk_oc_tsl_leave CHECK (is_leave IN ('Y','N')),
      CONSTRAINT uk_oc_tsl_date   UNIQUE (ts_header_id, entry_date),
      CONSTRAINT fk_oc_tsl_header FOREIGN KEY (ts_header_id)
        REFERENCES oc_timesheet_header(ts_header_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_TIMESHEET_LINE created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_TIMESHEET_LINE already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [3/5] OC_TIMESHEET_HEADER — audit trigger
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_tsh_audit
BEFORE INSERT OR UPDATE ON oc_timesheet_header
FOR EACH ROW
BEGIN
  -- Keep total + revenue consistent at the header level
  :NEW.total_hours := NVL(:NEW.billable_hours,0) + NVL(:NEW.non_billable_hours,0) + NVL(:NEW.leave_hours,0);
  IF :NEW.bill_rate_per_hr IS NOT NULL THEN
    :NEW.revenue := NVL(:NEW.billable_hours,0) * :NEW.bill_rate_per_hr;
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

PROMPT ============================================================
PROMPT [4/5] OC_TIMESHEET_LINE — audit trigger
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_tsl_audit
BEFORE INSERT OR UPDATE ON oc_timesheet_line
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
PROMPT [5/5] OC_TIMESHEET_LINE — rollup to header
PROMPT ============================================================

-- Rolls daily line hours up to the parent header after any line change.
-- Uses a statement-level trigger over the affected header set to avoid
-- mutating-table issues; recomputes from the lines each time.
CREATE OR REPLACE TRIGGER trg_oc_tsh_totals
FOR INSERT OR UPDATE OR DELETE ON oc_timesheet_line
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_ids t_ids;

  PROCEDURE remember(p_id NUMBER) IS
  BEGIN
    IF p_id IS NOT NULL THEN
      g_ids(p_id) := p_id;
    END IF;
  END;

AFTER EACH ROW IS
BEGIN
  IF INSERTING OR UPDATING THEN remember(:NEW.ts_header_id); END IF;
  IF UPDATING  OR DELETING  THEN remember(:OLD.ts_header_id); END IF;
END AFTER EACH ROW;

AFTER STATEMENT IS
  v_id NUMBER;
BEGIN
  v_id := g_ids.FIRST;
  WHILE v_id IS NOT NULL LOOP
    UPDATE oc_timesheet_header h
       SET (h.billable_hours, h.non_billable_hours) =
           (SELECT NVL(SUM(l.billable_hours),0), NVL(SUM(l.non_billable_hours),0)
              FROM oc_timesheet_line l
             WHERE l.ts_header_id = h.ts_header_id)
     WHERE h.ts_header_id = v_id;
    v_id := g_ids.NEXT(v_id);
  END LOOP;
END AFTER STATEMENT;
END trg_oc_tsh_totals;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/04_timesheet complete.
PROMPT ============================================================
