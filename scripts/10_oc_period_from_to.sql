--==============================================================
-- 10_oc_period_from_to.sql
-- Migrate OC_REVENUE_CALC from single period (PERIOD_LABEL)
-- to a date range (PERIOD_FROM, PERIOD_TO).
-- Idempotent — safe to re-run.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/5] Add PERIOD_FROM and PERIOD_TO columns
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_revenue_calc ADD (PERIOD_FROM DATE, PERIOD_TO DATE)';
  DBMS_OUTPUT.PUT_LINE('Columns PERIOD_FROM, PERIOD_TO added.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN  -- column already exists
      DBMS_OUTPUT.PUT_LINE('Columns already exist — skipping.');
    ELSE RAISE;
    END IF;
END;
/


PROMPT ============================================================
PROMPT [2/5] Backfill existing rows from PERIOD_LABEL
PROMPT ============================================================

BEGIN
  UPDATE oc_revenue_calc
     SET period_from = TRUNC(TO_DATE('01-' || period_label, 'DD-MON-YYYY'), 'MM'),
         period_to   = LAST_DAY(TO_DATE('01-' || period_label, 'DD-MON-YYYY'))
   WHERE period_from IS NULL
     AND period_label IS NOT NULL;
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' rows backfilled.');
  COMMIT;
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Backfill skipped (no data or already done): ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT [3/5] Drop old unique index and recreate with date range
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'DROP INDEX uk_oc_calc_posted_unique';
  DBMS_OUTPUT.PUT_LINE('Old unique index dropped.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1418 THEN  -- index does not exist
      DBMS_OUTPUT.PUT_LINE('Old index not found — skipping.');
    ELSE RAISE;
    END IF;
END;
/

-- RULE-VB-T11: only one Posted calc per (project, period range)
CREATE UNIQUE INDEX uk_oc_calc_posted_unique
  ON oc_revenue_calc(project_id, period_from, period_to,
       CASE WHEN status = 'Posted' THEN 1 ELSE NULL END);


PROMPT ============================================================
PROMPT [4/5] Drop old period index, create new one
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'DROP INDEX ix_oc_calc_period';
  DBMS_OUTPUT.PUT_LINE('Old period index dropped.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1418 THEN
      DBMS_OUTPUT.PUT_LINE('Old index not found — skipping.');
    ELSE RAISE;
    END IF;
END;
/

CREATE INDEX ix_oc_calc_period ON oc_revenue_calc(period_from, period_to);


PROMPT ============================================================
PROMPT [5/5] Make old columns nullable (keep for backward compat)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_revenue_calc MODIFY (PERIOD_LABEL VARCHAR2(10 CHAR) NULL)';
  DBMS_OUTPUT.PUT_LINE('PERIOD_LABEL made nullable.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1451 THEN  -- already nullable
      DBMS_OUTPUT.PUT_LINE('PERIOD_LABEL already nullable.');
    ELSE RAISE;
    END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_revenue_calc MODIFY (PERIOD_YEAR NULL)';
  DBMS_OUTPUT.PUT_LINE('PERIOD_YEAR made nullable.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1451 THEN
      DBMS_OUTPUT.PUT_LINE('PERIOD_YEAR already nullable.');
    ELSE RAISE;
    END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_revenue_calc MODIFY (PERIOD_MONTH NULL)';
  DBMS_OUTPUT.PUT_LINE('PERIOD_MONTH made nullable.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1451 THEN
      DBMS_OUTPUT.PUT_LINE('PERIOD_MONTH already nullable.');
    ELSE RAISE;
    END IF;
END;
/


PROMPT >> 10_oc_period_from_to.sql complete.
