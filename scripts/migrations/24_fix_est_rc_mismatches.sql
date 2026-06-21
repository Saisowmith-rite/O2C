--==============================================================
-- migrations/24_fix_est_rc_mismatches.sql
-- O2C Platform — Fix all oc_estimation.rate_card_id mismatches
--
-- Problem:
--   Migrations 22-23 only backfilled estimations where rate_card_id
--   was NULL.  Estimations created while the onClientSelectedChain
--   items[0] bug was active (pre-fix) have a non-null but WRONG
--   rate_card_id (e.g. EST-2026-100065 Test004 → RC-2026-100055
--   Test028 instead of RC-2026-100031 Test004).
--
--   After migration 23, oc_opportunities_master.rate_card_id is now
--   the canonical authoritative value for all opportunities.
--   Any estimation whose rate_card_id differs from master must be
--   corrected.
--
-- Steps:
--   1. Show mismatches BEFORE the fix.
--   2. Update oc_estimation.rate_card_id to match master for all
--      mismatched rows (only where opportunity_id is set).
--   3. Verify — all counts should be 0.
--
-- Idempotent.  Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Pre-fix — Mismatched estimations
PROMPT ============================================================
SELECT e.estimation_id,
       e.estimation_number,
       e.opportunity_name,
       e.rate_card_id       AS est_rc_id,
       om.rate_card_id      AS canonical_rc_id,
       rc_e.rate_card_number AS est_rc_number,
       rc_c.rate_card_number AS canonical_rc_number
  FROM oc_estimation e
  JOIN oc_opportunities_master om ON om.opportunity_id = e.opportunity_id
  LEFT JOIN oc_rate_card rc_e ON rc_e.rate_card_id = e.rate_card_id
  LEFT JOIN oc_rate_card rc_c ON rc_c.rate_card_id = om.rate_card_id
 WHERE NVL(e.rate_card_id, -1) <> NVL(om.rate_card_id, -2)
 ORDER BY e.estimation_id
/


PROMPT ============================================================
PROMPT Step 1 — Correct mismatched oc_estimation.rate_card_id
PROMPT ============================================================
DECLARE
  l_count NUMBER := 0;
BEGIN
  UPDATE oc_estimation e
     SET e.rate_card_id = (
           SELECT om.rate_card_id
             FROM oc_opportunities_master om
            WHERE om.opportunity_id = e.opportunity_id
              AND ROWNUM = 1
         ),
         e.updated_on = SYSTIMESTAMP
   WHERE e.opportunity_id IS NOT NULL
     AND EXISTS (
           SELECT 1
             FROM oc_opportunities_master om
            WHERE om.opportunity_id = e.opportunity_id
              AND om.rate_card_id IS NOT NULL
              AND NVL(e.rate_card_id, -1) <> om.rate_card_id
         );
  l_count := SQL%ROWCOUNT;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Corrected ' || l_count || ' estimation(s).');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Step 1 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Verify — should all be 0
PROMPT ============================================================
SELECT 'EST rate_card_id mismatch vs master' AS check_name, COUNT(*) AS cnt
  FROM oc_estimation e
  JOIN oc_opportunities_master om ON om.opportunity_id = e.opportunity_id
 WHERE NVL(e.rate_card_id, -1) <> NVL(om.rate_card_id, -2)
UNION ALL
SELECT 'EST without rate_card_id (has opp_id)', COUNT(*)
  FROM oc_estimation
 WHERE rate_card_id IS NULL AND opportunity_id IS NOT NULL
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 24 complete.
PROMPT ============================================================
