--==============================================================
-- migrations/17_vol_billing_test_patch.sql
-- Patch for migration 16 — adds missing fields on seeded rate cards
--
-- Fixes for 10 test scenario rate cards (created_by = 'SEED',
-- opportunity_name LIKE 'Case %'):
--   1. Inserts a matching row in OC_OPPORTUNITIES_MASTER for each
--      rate card (idempotent — skips if name already exists).
--   2. Updates OC_RATE_CARD:
--        opportunity_id      → FK to the new opportunity row
--        effective_start_date → DATE '2025-01-01'
--        effective_end_date   → DATE '2028-12-31'
--
-- Safe to re-run: INSERT is guarded by the UQ_OPP_NAME constraint
-- and the UPDATE is idempotent.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

DECLARE
  l_cust_id  NUMBER;
  l_opp_id   NUMBER;
  l_rc_count NUMBER := 0;

  TYPE t_name_tab IS TABLE OF VARCHAR2(200) INDEX BY PLS_INTEGER;
  l_names t_name_tab;

BEGIN
  -- ── Resolve Tata Motors customer_id ──────────────────────────
  SELECT customer_id INTO l_cust_id
    FROM oc_customer
   WHERE customer_code = 'TATA-MOT';

  DBMS_OUTPUT.PUT_LINE('Customer id = ' || l_cust_id);

  -- ── Collect the 10 case names (must match what mk_rc inserted) ─
  l_names(1)  := 'Case 1 — Flat Rate No Deadband MBG';
  l_names(2)  := 'Case 2 — Slab Incremental MBG';
  l_names(3)  := 'Case 3 — Slab Bulk MBG';
  l_names(4)  := 'Case 4a1 — Fixed+Tier Based (Deadband Vol)';
  l_names(5)  := 'Case 4a2 — Fixed+Tier Based (Baseline Vol)';
  l_names(6)  := 'Case 4b — Fixed+Flat Deadband';
  l_names(7)  := 'Case 4c — Fixed+Tier Range Based Deadband';
  l_names(8)  := 'Case 5a — Flat Rate+Tier Based (Deadband Vol)';
  l_names(9)  := 'Case 5b — Flat Rate+Flat Deadband';
  l_names(10) := 'Case 5c — Flat Rate+Tier Range Based Deadband';

  FOR i IN 1..10 LOOP
    -- 1. Upsert opportunity record (skip if name already exists)
    BEGIN
      INSERT INTO oc_opportunities_master (
        opportunity_name, client_id, status, created_by, created_on
      ) VALUES (
        l_names(i), l_cust_id, 'Open', 'SEED', SYSTIMESTAMP
      ) RETURNING opportunity_id INTO l_opp_id;
      DBMS_OUTPUT.PUT_LINE('  Created opportunity: ' || l_names(i) || ' id=' || l_opp_id);
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        SELECT opportunity_id INTO l_opp_id
          FROM oc_opportunities_master
         WHERE opportunity_name = l_names(i);
        DBMS_OUTPUT.PUT_LINE('  Opportunity exists: ' || l_names(i) || ' id=' || l_opp_id);
    END;

    -- 2. Update the matching rate card
    UPDATE oc_rate_card
       SET opportunity_id       = l_opp_id,
           effective_start_date = DATE '2025-01-01',
           effective_end_date   = DATE '2028-12-31',
           updated_by           = 'SEED',
           updated_on           = SYSTIMESTAMP
     WHERE opportunity_name = l_names(i)
       AND created_by       = 'SEED';

    l_rc_count := l_rc_count + SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('  Rate card updated for: ' || l_names(i));
  END LOOP;

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('');
  DBMS_OUTPUT.PUT_LINE('>> Patch complete. Rate cards updated: ' || l_rc_count);

EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
    RAISE;
END;
/

-- ── Verification ─────────────────────────────────────────────────
PROMPT
PROMPT ── Patched rate cards ───────────────────────────────────────
SELECT rc.rate_card_id,
       rc.opportunity_name        AS rc_opp_name,
       o.opportunity_name         AS opp_master_name,
       rc.opportunity_id,
       rc.effective_start_date,
       rc.effective_end_date
  FROM oc_rate_card rc
  LEFT JOIN oc_opportunities_master o ON o.opportunity_id = rc.opportunity_id
 WHERE rc.created_by = 'SEED'
   AND rc.opportunity_name LIKE 'Case %'
 ORDER BY rc.rate_card_id;

PROMPT >> migrations/17_vol_billing_test_patch.sql complete.
