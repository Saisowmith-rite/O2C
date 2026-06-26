--==============================================================
-- features/labor_rates_all_models/02_backfill_rls_bill_rates.sql
-- O2C Platform — Backfill BASE_BILL_RATE_PER_HR and RC_LABOR_LINE_ID
--                for existing RLS lines across all models
--
-- Step 1: Stamp BASE_BILL_RATE_PER_HR where RC_LABOR_LINE_ID
--         already set (T&M lines wired by migration 26).
--
-- Step 2: Auto-match RC_LABOR_LINE_ID for non-T&M lines that
--         have a rate card linked and a matching labour line
--         on (rate_card_id, client_role_id, country). Also
--         stamps BASE_BILL_RATE_PER_HR for these newly matched lines.
--
-- Step 3: Apply any saved discount_pct to BILL_RATE_PER_HR
--         for all Billable lines that now have a base rate.
--
-- Idempotent: all three steps guard with IS NULL checks.
-- Depends on: 01_add_base_bill_rate.sql, migration 26
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] Stamp BASE_BILL_RATE_PER_HR from already-wired RC lines
PROMPT ============================================================

BEGIN
  UPDATE oc_est_rls_line rls
     SET rls.base_bill_rate_per_hr = (
           SELECT lbl.bill_rate_per_hour
             FROM oc_rc_labor_line lbl
            WHERE lbl.line_id = rls.rc_labor_line_id
         )
   WHERE rls.rc_labor_line_id      IS NOT NULL
     AND rls.base_bill_rate_per_hr IS NULL;
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' rows stamped (already-wired lines).');
END;
/

PROMPT ============================================================
PROMPT [2/3] Auto-match RC_LABOR_LINE_ID for unbound lines
PROMPT ============================================================

BEGIN
  UPDATE oc_est_rls_line rls
     SET (rls.rc_labor_line_id, rls.base_bill_rate_per_hr) = (
           SELECT lbl.line_id, lbl.bill_rate_per_hour
             FROM oc_rc_labor_line lbl
             JOIN oc_estimation    est ON est.rate_card_id      = lbl.rate_card_id
                                      AND est.estimation_id     = rls.estimation_id
             JOIN oc_country       c   ON c.country_id          = rls.country_id
                                      AND c.country_name        = lbl.country
            WHERE lbl.role_catalogue_id = rls.client_role_id
              AND ROWNUM = 1
         )
   WHERE rls.rc_labor_line_id      IS NULL
     AND rls.client_role_id        IS NOT NULL
     AND rls.base_bill_rate_per_hr IS NULL
     AND EXISTS (
           SELECT 1
             FROM oc_estimation est
            WHERE est.estimation_id = rls.estimation_id
              AND est.rate_card_id IS NOT NULL
         );
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' rows auto-matched and stamped.');
END;
/

PROMPT ============================================================
PROMPT [3/3] Apply existing discount to BILL_RATE_PER_HR
PROMPT ============================================================

BEGIN
  UPDATE oc_est_rls_line rls
     SET rls.bill_rate_per_hr =
           rls.base_bill_rate_per_hr
           * (1 - NVL(
                    (SELECT adj.discount_pct / 100
                       FROM oc_est_adjust_revenue adj
                      WHERE adj.estimation_id = rls.estimation_id),
                    0)
             )
   WHERE rls.base_bill_rate_per_hr IS NOT NULL
     AND rls.billing_status         = 'Billable';
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' Billable rows updated with discounted bill rate.');
END;
/

COMMIT;

PROMPT >> 02_backfill_rls_bill_rates.sql complete.
