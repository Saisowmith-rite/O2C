--==============================================================
-- migrations/26_tm_estimation_wiring.sql
-- O2C Platform — T&M Model Estimation Wiring
--
-- Adds RC_LABOR_LINE_ID to OC_EST_RLS_LINE so each RLS line on a
-- Labor / T&M estimation can be pinned to the exact rate-card labor
-- line that supplies its bill rate.  compute_pnl then resolves the
-- current bill_rate_per_hour from OC_RC_LABOR_LINE at compute time
-- (same pattern as compute_vol_rev reading from OC_RC_VOL_LINE).
--
-- Run once; idempotent (ALTER TABLE is guarded by exception).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] Add RC_LABOR_LINE_ID column to OC_EST_RLS_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_est_rls_line ADD (
       RC_LABOR_LINE_ID NUMBER,
       CONSTRAINT fk_oc_erls_labor_line
         FOREIGN KEY (rc_labor_line_id)
         REFERENCES oc_rc_labor_line(line_id)
     )';
  DBMS_OUTPUT.PUT_LINE('Added rc_labor_line_id to oc_est_rls_line.');
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1430 THEN   -- ORA-01430: column already exists
      DBMS_OUTPUT.PUT_LINE('rc_labor_line_id already present — skipped.');
    ELSE
      RAISE;
    END IF;
END;
/

BEGIN EXECUTE IMMEDIATE
  'CREATE INDEX ix_oc_erls_labor_line ON oc_est_rls_line(rc_labor_line_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/2] Back-fill rc_labor_line_id for existing T&M RLS lines
-- Matches on rate_card_id (from estimation header) + role_catalogue_id
-- The RLS line stores the corp role (role_id); the labor line stores
-- the client role catalogue (role_catalogue_id).  Where client_role_id
-- on the RLS maps to a role in oc_role_catalogue, we can correlate.
-- Rows that cannot be matched are left NULL (no-op on P&L — falls back
-- to the stored bill_rate_per_hr).
PROMPT ============================================================

BEGIN
  UPDATE oc_est_rls_line rls
     SET rc_labor_line_id = (
           SELECT ll.line_id
             FROM oc_rc_labor_line ll
             JOIN oc_estimation    est ON est.rate_card_id = ll.rate_card_id
            WHERE est.estimation_id    = rls.estimation_id
              AND est.model            = 'Labor / T&M'
              AND ll.role_catalogue_id = rls.client_role_id
              AND ROWNUM = 1
         )
   WHERE rls.rc_labor_line_id IS NULL
     AND EXISTS (
           SELECT 1 FROM oc_estimation e
            WHERE e.estimation_id = rls.estimation_id
              AND e.model = 'Labor / T&M'
         );
  DBMS_OUTPUT.PUT_LINE('Back-filled ' || SQL%ROWCOUNT || ' RLS row(s).');
  COMMIT;
END;
/

PROMPT >> migrations/26_tm_estimation_wiring.sql complete.
