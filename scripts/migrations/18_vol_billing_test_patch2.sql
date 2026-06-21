--==============================================================
-- migrations/18_vol_billing_test_patch2.sql
-- Patch 2 for volume billing test scenarios (migrations 16 + 17)
--
-- Fixes:
--   1. OC_RATE_CARD — reduce effective_end_date to one year
--        (2025-01-01 → 2025-12-31) for all 10 seeded rate cards
--   2. OC_RC_VOL_LINE — populate effective_start_date / effective_end_date
--        (2025-01-01 → 2025-12-31) for all 10 seeded rate card lines
--
-- Safe to re-run — both UPDATEs are idempotent.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

DECLARE
  l_rc_rows  NUMBER;
  l_ln_rows  NUMBER;
BEGIN
  -- ── 1. Fix header effective_end_date ─────────────────────────
  UPDATE oc_rate_card
     SET effective_end_date = DATE '2025-12-31',
         updated_by         = 'SEED',
         updated_on         = SYSTIMESTAMP
   WHERE created_by       = 'SEED'
     AND opportunity_name LIKE 'Case %';

  l_rc_rows := SQL%ROWCOUNT;
  DBMS_OUTPUT.PUT_LINE('Rate card headers updated: ' || l_rc_rows);

  -- ── 2. Populate line dates ────────────────────────────────────
  UPDATE oc_rc_vol_line l
     SET effective_start_date = DATE '2025-01-01',
         effective_end_date   = DATE '2025-12-31',
         updated_by           = 'SEED',
         updated_on           = SYSTIMESTAMP
   WHERE l.created_by = 'SEED'
     AND EXISTS (
       SELECT 1 FROM oc_rate_card rc
        WHERE rc.rate_card_id     = l.rate_card_id
          AND rc.created_by       = 'SEED'
          AND rc.opportunity_name LIKE 'Case %'
     );

  l_ln_rows := SQL%ROWCOUNT;
  DBMS_OUTPUT.PUT_LINE('Rate card lines updated:   ' || l_ln_rows);

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('>> Patch 2 complete.');

EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
    RAISE;
END;
/

-- ── Verification ──────────────────────────────────────────────
PROMPT
PROMPT ── Header dates ─────────────────────────────────────────────
SELECT rc.rate_card_id,
       rc.opportunity_name,
       rc.effective_start_date,
       rc.effective_end_date
  FROM oc_rate_card rc
 WHERE rc.created_by       = 'SEED'
   AND rc.opportunity_name LIKE 'Case %'
 ORDER BY rc.rate_card_id;

PROMPT
PROMPT ── Line dates ────────────────────────────────────────────────
SELECT l.line_id,
       rc.opportunity_name,
       l.effective_start_date,
       l.effective_end_date
  FROM oc_rc_vol_line l
  JOIN oc_rate_card rc ON rc.rate_card_id = l.rate_card_id
 WHERE rc.created_by       = 'SEED'
   AND rc.opportunity_name LIKE 'Case %'
 ORDER BY l.line_id;

PROMPT >> migrations/18_vol_billing_test_patch2.sql complete.
