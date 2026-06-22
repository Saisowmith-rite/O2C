--==============================================================
-- migrations/23_fix_opp_master_rate_card_id.sql
-- O2C Platform — Fix oc_opportunities_master.rate_card_id
--
-- Problems:
--   A) oc_opportunities_master.rate_card_id was added in migration 20
--      but never backfilled from existing oc_rate_card rows.
--      44 opportunities have rate_card_id = NULL.
--
--   B) 7 estimations still have rate_card_id = NULL because Step 2 of
--      migration 22 couldn't resolve them (master had no rate_card_id).
--
--   C) EST-2026-100064 (Test003) has rate_card_id=47 (RC Test020) —
--      wrong link created before the JSON-parse fix.  Correct value
--      is rate_card_id=30 (RC-2026-100030 Test003).
--
-- Steps:
--   1. Backfill oc_opportunities_master.rate_card_id from oc_rate_card
--      using the opportunity_id FK (set in migration 22 Step 1).
--      Prefer Approved status, then newest rate_card_id.
--
--   2. Re-run oc_estimation.rate_card_id backfill for remaining 7.
--
--   3. Fix EST-2026-100064 — set rate_card_id to the canonical value
--      from oc_opportunities_master (Test003 → RC-2026-100030).
--
-- Idempotent.  Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT Step 1 — Backfill oc_opportunities_master.rate_card_id
PROMPT         (prefer Approved, then newest rate_card_id)
PROMPT ============================================================
DECLARE
  l_count NUMBER := 0;
BEGIN
  UPDATE oc_opportunities_master om
     SET om.rate_card_id = (
           SELECT rc.rate_card_id
             FROM (
               SELECT rate_card_id,
                      ROW_NUMBER() OVER (
                        ORDER BY CASE status WHEN 'Approved' THEN 1 ELSE 2 END,
                                 rate_card_id DESC
                      ) AS rn
                 FROM oc_rate_card rc_inner
                WHERE rc_inner.opportunity_id = om.opportunity_id
                  AND rc_inner.status <> 'Cancelled'
             ) rc
            WHERE rc.rn = 1
         )
   WHERE om.rate_card_id IS NULL;
  l_count := SQL%ROWCOUNT;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Backfilled ' || l_count || ' opportunity master row(s) with rate_card_id.');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Step 1 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Step 2 — Re-run estimation rate_card_id backfill (7 rows)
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
         )
   WHERE e.rate_card_id IS NULL
     AND e.opportunity_id IS NOT NULL;
  l_count := SQL%ROWCOUNT;
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Backfilled ' || l_count || ' estimation(s) with rate_card_id.');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('Step 2 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Step 3 — Fix EST-2026-100064 (Test003 → RC-2026-100030)
PROMPT ============================================================
DECLARE
  l_correct_rc NUMBER;
BEGIN
  -- Get the canonical rate_card_id for the opportunity linked to EST-2026-100064
  SELECT om.rate_card_id
    INTO l_correct_rc
    FROM oc_estimation e
    JOIN oc_opportunities_master om ON om.opportunity_id = e.opportunity_id
   WHERE e.estimation_id = 64;

  UPDATE oc_estimation
     SET rate_card_id = l_correct_rc,
         updated_on   = SYSTIMESTAMP
   WHERE estimation_id = 64
     AND (rate_card_id <> l_correct_rc OR rate_card_id IS NULL);

  IF SQL%ROWCOUNT > 0 THEN
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('EST-2026-100064 rate_card_id corrected to ' || l_correct_rc || '.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('EST-2026-100064 already correct (rate_card_id=' || l_correct_rc || ').');
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    DBMS_OUTPUT.PUT_LINE('Step 3: EST-2026-100064 or its opportunity not found — skip.');
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Step 3 error: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT Verify — final linkage state
PROMPT ============================================================
SELECT 'RC without opportunity_id'         AS check_name, COUNT(*) AS cnt
  FROM oc_rate_card
 WHERE opportunity_id IS NULL AND opportunity_name IS NOT NULL
UNION ALL
SELECT 'EST without rate_card_id',          COUNT(*)
  FROM oc_estimation
 WHERE rate_card_id IS NULL AND opportunity_id IS NOT NULL
UNION ALL
SELECT 'OPP_MASTER without rate_card_id',   COUNT(*)
  FROM oc_opportunities_master
 WHERE rate_card_id IS NULL
UNION ALL
SELECT 'EST rate_card_id mismatch vs master', COUNT(*)
  FROM oc_estimation e
  JOIN oc_opportunities_master om ON om.opportunity_id = e.opportunity_id
 WHERE e.rate_card_id <> om.rate_card_id
/

PROMPT
PROMPT ============================================================
PROMPT  Migration 23 complete.  All 4 verify counts should be 0.
PROMPT ============================================================
