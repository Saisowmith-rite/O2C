--==============================================================
-- migrations/19_vol_billing_estimations.sql
-- Volume Billing — Estimations for 10 test rate cards
--
-- Creates one estimation per rate card (Jan–Dec 2025, Volume model)
-- with one oc_est_vol_line and 12 oc_est_vol_monthly rows each.
--
-- Volume pattern per month (4 months each):
--   Months 1–4 : in-band / baseline volume
--   Months 5–8 : above deadband (ARC) or high volume
--   Months 9–12: below deadband (RRC) or low volume
--
-- Prerequisites: migrations 16, 17, 18 must have run.
-- Idempotent: guarded by created_by = 'SEED' + rate_card_id check.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

DECLARE
  l_cust_id  NUMBER;
  l_item_id  NUMBER;
  l_unit_id  NUMBER;
  l_proj_id  NUMBER;

  l_est_id   NUMBER;
  l_line_id  NUMBER;
  l_opp_id   NUMBER;
  l_rc_id    NUMBER;
  l_rcl_id   NUMBER;

  l_vol_a    NUMBER;  -- months 1–4
  l_vol_b    NUMBER;  -- months 5–8
  l_vol_c    NUMBER;  -- months 9–12
  l_vol      NUMBER;
  l_month    NUMBER;

  l_est_count NUMBER := 0;

  -- ── Helper: create estimation header ───────────────────────
  PROCEDURE mk_est(
    p_name   VARCHAR2,
    p_cust   NUMBER,
    p_opp_id NUMBER,
    p_rc_id  NUMBER,
    p_proj   NUMBER,
    p_est    OUT NUMBER
  ) IS
  BEGIN
    INSERT INTO oc_estimation (
      estimation_name, client_id, opportunity_name,
      opportunity_id, project_id, model,
      currency_code, rate_card_id,
      start_date, end_date,
      status, created_by
    ) VALUES (
      p_name, p_cust, p_name,
      p_opp_id, p_proj, 'Volume',
      'USD', p_rc_id,
      DATE '2025-01-01', DATE '2025-12-31',
      'Draft', 'SEED'
    ) RETURNING estimation_id INTO p_est;
  END;

  -- ── Helper: create vol line + 12 monthly rows ───────────────
  PROCEDURE mk_vol_months(
    p_est    NUMBER,
    p_rcl    NUMBER,
    p_item   NUMBER,
    p_unit   NUMBER,
    p_vol_a  NUMBER,   -- months 1–4  (in-band / baseline)
    p_vol_b  NUMBER,   -- months 5–8  (ARC / high)
    p_vol_c  NUMBER,   -- months 9–12 (RRC / low)
    p_line   OUT NUMBER
  ) IS
    v_vol NUMBER;
  BEGIN
    INSERT INTO oc_est_vol_line (
      estimation_id, line_no, item_id, unit_id,
      rate_card_line_id, is_active, created_by
    ) VALUES (
      p_est, 1, p_item, p_unit,
      p_rcl, 'Y', 'SEED'
    ) RETURNING line_id INTO p_line;

    FOR m IN 1..12 LOOP
      v_vol := CASE
                 WHEN m <= 4 THEN p_vol_a
                 WHEN m <= 8 THEN p_vol_b
                 ELSE p_vol_c
               END;
      INSERT INTO oc_est_vol_monthly (
        line_id, period_year, period_month, month_index, est_volume, created_by
      ) VALUES (
        p_line, 2025, m, m, v_vol, 'SEED'
      );
    END LOOP;
  END;

BEGIN
  -- ── Resolve master data ─────────────────────────────────────
  SELECT customer_id INTO l_cust_id FROM oc_customer WHERE customer_code = 'TATA-MOT';
  SELECT item_id     INTO l_item_id FROM oc_catalogue_item WHERE item_name = 'Invoices Processed';
  SELECT unit_id     INTO l_unit_id FROM oc_catalogue_unit WHERE unit_name = 'Per Invoice';
  SELECT project_id  INTO l_proj_id FROM oc_project WHERE project_number = 'PRJ-VOLTEST-001';

  DBMS_OUTPUT.PUT_LINE('Master data resolved. Customer=' || l_cust_id || ' Project=' || l_proj_id);

  -- ============================================================
  -- CASE 1 — Flat Rate, No Deadband, MBG=12,000, Rate=12
  --   Volumes: 500 (< MBG → 12,000) | 1,500 (18,000) | 800 (< MBG → 12,000)
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 1 — Flat Rate No Deadband MBG';

  mk_est('Est: Case 1 — Flat Rate No Deadband MBG', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 500, 1500, 800, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 1: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 2 — Slab Incremental, MBG=12,000
  --   Volumes: 5,000 | 70,000 | 120,000
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 2 — Slab Incremental MBG';

  mk_est('Est: Case 2 — Slab Incremental MBG', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 5000, 70000, 120000, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 2: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 3 — Slab Bulk, MBG=12,000
  --   Volumes: 5,000 | 70,000 | 120,000
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 3 — Slab Bulk MBG';

  mk_est('Est: Case 3 — Slab Bulk MBG', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 5000, 70000, 120000, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 3: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 4a1 — Fixed Amount + Tier Based (Deadband Vol)
  --   Baseline=4,000 | Upper=4,400 | Lower=3,800
  --   Volumes: 4,000 (in-band) | 4,600 (ARC T1) | 3,700 (RRC T1)
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 4a1 — Fixed+Tier Based (Deadband Vol)';

  mk_est('Est: Case 4a1 — Fixed+Tier Based (Deadband Vol)', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 4000, 4600, 3700, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 4a1: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 4a2 — Fixed Amount + Tier Based (Baseline Vol)
  --   Volumes: 4,000 (in-band) | 4,600 (ARC) | 3,700 (RRC)
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 4a2 — Fixed+Tier Based (Baseline Vol)';

  mk_est('Est: Case 4a2 — Fixed+Tier Based (Baseline Vol)', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 4000, 4600, 3700, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 4a2: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 4b — Fixed Amount + Flat Deadband
  --   Volumes: 4,300 (in-band) | 4,600 (ARC) | 3,500 (RRC → MBG)
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 4b — Fixed+Flat Deadband';

  mk_est('Est: Case 4b — Fixed+Flat Deadband', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 4300, 4600, 3500, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 4b: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 4c — Fixed Amount + Tier Range Based Deadband
  --   Volumes: 4,000 (in-band) | 4,600 (ARC T1 → +500) | 3,700 (RRC T1 → -500)
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 4c — Fixed+Tier Range Based Deadband';

  mk_est('Est: Case 4c — Fixed+Tier Range Based Deadband', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 4000, 4600, 3700, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 4c: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 5a — Flat Rate + Tier Based Deadband (Deadband Vol)
  --   Rate=50, Baseline=4,000 | Upper=4,400 | Lower=3,800
  --   Volumes: 4,000 (in-band) | 4,600 (ARC T1 @45) | 3,700 (RRC T1 @47.5)
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 5a — Flat Rate+Tier Based (Deadband Vol)';

  mk_est('Est: Case 5a — Flat Rate+Tier Based (Deadband Vol)', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 4000, 4600, 3700, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 5a: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 5b — Flat Rate + Flat Deadband
  --   Volumes: 4,300 (in-band) | 4,600 (ARC @39) | 3,500 (RRC @38)
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 5b — Flat Rate+Flat Deadband';

  mk_est('Est: Case 5b — Flat Rate+Flat Deadband', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 4300, 4600, 3500, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 5b: est=' || l_est_id || ' line=' || l_line_id);

  -- ============================================================
  -- CASE 5c — Flat Rate + Tier Range Based Deadband
  --   Volumes: 4,000 (in-band) | 4,600 (ARC T1 → +500) | 3,700 (RRC T1 → -500)
  -- ============================================================
  SELECT rc.rate_card_id, rc.opportunity_id, l.line_id
    INTO l_rc_id, l_opp_id, l_rcl_id
    FROM oc_rate_card rc JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
   WHERE rc.opportunity_name = 'Case 5c — Flat Rate+Tier Range Based Deadband';

  mk_est('Est: Case 5c — Flat Rate+Tier Range Based Deadband', l_cust_id, l_opp_id, l_rc_id, l_proj_id, l_est_id);
  mk_vol_months(l_est_id, l_rcl_id, l_item_id, l_unit_id, 4000, 4600, 3700, l_line_id);
  l_est_count := l_est_count + 1;
  DBMS_OUTPUT.PUT_LINE('Case 5c: est=' || l_est_id || ' line=' || l_line_id);

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('');
  DBMS_OUTPUT.PUT_LINE('>> ' || l_est_count || ' estimations created successfully.');

EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
    RAISE;
END;
/

-- ── Verification ─────────────────────────────────────────────────
PROMPT
PROMPT ── Estimations created ───────────────────────────────────────
SELECT e.estimation_id,
       e.estimation_number,
       e.estimation_name,
       e.start_date,
       e.end_date,
       e.status
  FROM oc_estimation e
 WHERE e.created_by = 'SEED'
   AND e.estimation_name LIKE 'Est: Case %'
 ORDER BY e.estimation_id;

PROMPT
PROMPT ── Vol lines + monthly row counts ───────────────────────────
SELECT e.estimation_id,
       e.estimation_name,
       vl.line_id,
       COUNT(vm.monthly_id) AS monthly_rows,
       MIN(vm.est_volume)   AS min_vol,
       MAX(vm.est_volume)   AS max_vol
  FROM oc_estimation     e
  JOIN oc_est_vol_line   vl ON vl.estimation_id = e.estimation_id
  JOIN oc_est_vol_monthly vm ON vm.line_id       = vl.line_id
 WHERE e.created_by = 'SEED'
   AND e.estimation_name LIKE 'Est: Case %'
 GROUP BY e.estimation_id, e.estimation_name, vl.line_id
 ORDER BY e.estimation_id;

PROMPT >> migrations/19_vol_billing_estimations.sql complete.
