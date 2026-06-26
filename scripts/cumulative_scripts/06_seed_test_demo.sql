--==============================================================
-- cumulative_scripts/06_seed_test_demo.sql
-- OPTIONAL test/demo data — volume billing test scenarios.
-- NOT part of the standard install.
-- Run manually only in non-production environments.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ============================================================
-- SOURCE: migrations/16_vol_billing_test_scenarios.sql
-- ============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

DECLARE
  l_cust_id  NUMBER;
  l_item_id  NUMBER;
  l_unit_id  NUMBER;
  l_proj_id  NUMBER;

  -- Rate card IDs
  l_rc1    NUMBER;
  l_rc2    NUMBER;
  l_rc3    NUMBER;
  l_rc4a1  NUMBER;
  l_rc4a2  NUMBER;
  l_rc4b   NUMBER;
  l_rc4c   NUMBER;
  l_rc5a   NUMBER;
  l_rc5b   NUMBER;
  l_rc5c   NUMBER;

  -- Line IDs
  l_ln1    NUMBER;
  l_ln2    NUMBER;
  l_ln3    NUMBER;
  l_ln4a1  NUMBER;
  l_ln4a2  NUMBER;
  l_ln4b   NUMBER;
  l_ln4c   NUMBER;
  l_ln5a   NUMBER;
  l_ln5b   NUMBER;
  l_ln5c   NUMBER;

  -- Calc IDs
  l_calc   NUMBER;

  PROCEDURE mk_rc(
    p_name  VARCHAR2,
    p_cust  NUMBER,
    p_rc    OUT NUMBER
  ) IS
  BEGIN
    INSERT INTO oc_rate_card (
      client_id, opportunity_name, currency_code,
      revenue_model, status, created_by
    ) VALUES (
      p_cust, p_name, 'USD',
      'Volume', 'Approved', 'SEED'
    ) RETURNING rate_card_id INTO p_rc;
  END;

  PROCEDURE mk_calc(
    p_cust    NUMBER,
    p_proj    NUMBER,
    p_rc      NUMBER,
    p_label   VARCHAR2,
    p_year    NUMBER,
    p_month   NUMBER,
    p_calc    OUT NUMBER
  ) IS
  BEGIN
    INSERT INTO oc_revenue_calc (
      customer_id, project_id, rate_card_id,
      period_label, period_year, period_month,
      currency_code, status, created_by
    ) VALUES (
      p_cust, p_proj, p_rc,
      p_label, p_year, p_month,
      'USD', 'Draft', 'SEED'
    ) RETURNING calc_id INTO p_calc;
  END;

BEGIN
  -- ── Resolve master data ───────────────────────────────────
  SELECT customer_id INTO l_cust_id
    FROM oc_customer WHERE customer_code = 'TATA-MOT';

  SELECT item_id INTO l_item_id
    FROM oc_catalogue_item WHERE item_name = 'Invoices Processed';

  SELECT unit_id INTO l_unit_id
    FROM oc_catalogue_unit WHERE unit_name = 'Per Invoice';

  -- ── Test project (idempotent) ─────────────────────────────
  BEGIN
    SELECT project_id INTO l_proj_id
      FROM oc_project WHERE project_number = 'PRJ-VOLTEST-001';
    DBMS_OUTPUT.PUT_LINE('Project PRJ-VOLTEST-001 already exists id=' || l_proj_id);
  EXCEPTION WHEN NO_DATA_FOUND THEN
    INSERT INTO oc_project (
      project_number, project_name, customer_id, status, created_by
    ) VALUES (
      'PRJ-VOLTEST-001', 'Vol Billing Test Project', l_cust_id, 'Active', 'SEED'
    ) RETURNING project_id INTO l_proj_id;
    DBMS_OUTPUT.PUT_LINE('Created PRJ-VOLTEST-001 id=' || l_proj_id);
  END;

  -- ============================================================
  -- CASE 1 — Flat Rate, No Deadband, MBG = 12,000, Rate = 12
  --
  -- Scenario A: Vol  500 →  500 × 12 =  6,000 < MBG → bill 12,000
  -- Scenario B: Vol 1500 → 1500 × 12 = 18,000 > MBG → bill 18,000
  -- ============================================================
  mk_rc('Case 1 — Flat Rate No Deadband MBG', l_cust_id, l_rc1);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, rate,
    mbg_applicable, mbg_amount,
    deadband_applicable, created_by
  ) VALUES (
    l_rc1, 1, l_item_id, l_unit_id,
    'Flat', 12,
    'Yes', 12000,
    'No', 'SEED'
  ) RETURNING line_id INTO l_ln1;

  -- Calc A: Vol 500 → should hit MBG (12,000)
  mk_calc(l_cust_id, l_proj_id, l_rc1, 'Jan-2026', 2026, 1, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln1, 1, 'Flat', 500, 'SEED');

  -- Calc B: Vol 1500 → 18,000 (above MBG)
  mk_calc(l_cust_id, l_proj_id, l_rc1, 'Feb-2026', 2026, 2, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln1, 1, 'Flat', 1500, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 1: RC=' || l_rc1 || ' Line=' || l_ln1);

  -- ============================================================
  -- CASE 2 — Slab Incremental, MBG = 12,000
  --
  -- Slabs: 1–10,000 @ 10 | 10,001–50,000 @ 9 | 50,001+ @ 8.5
  -- Vol 70,000:
  --   10,000 × 10  = 100,000
  --   40,000 × 9   = 360,000
  --   20,000 × 8.5 = 170,000
  --   Total        = 630,000
  -- ============================================================
  mk_rc('Case 2 — Slab Incremental MBG', l_cust_id, l_rc2);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type,
    mbg_applicable, mbg_amount,
    deadband_applicable, created_by
  ) VALUES (
    l_rc2, 1, l_item_id, l_unit_id,
    'Slab Incremental',
    'Yes', 12000,
    'No', 'SEED'
  ) RETURNING line_id INTO l_ln2;

  INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to,   slab_rate, created_by) VALUES (l_ln2, 1,     1,  10000, 10,  'SEED');
  INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to,   slab_rate, created_by) VALUES (l_ln2, 2, 10001,  50000,  9,  'SEED');
  INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to,   slab_rate, created_by) VALUES (l_ln2, 3, 50001,   NULL,  8.5,'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc2, 'Mar-2026', 2026, 3, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln2, 1, 'Slab Incremental', 70000, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 2: RC=' || l_rc2 || ' Line=' || l_ln2);

  -- ============================================================
  -- CASE 3 — Slab Bulk, MBG = 12,000
  --
  -- Same slabs as Case 2.
  -- Vol 70,000: falls in Slab 3 (50,001+) → all units @ 8.5
  --   70,000 × 8.5 = 595,000
  -- ============================================================
  mk_rc('Case 3 — Slab Bulk MBG', l_cust_id, l_rc3);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type,
    mbg_applicable, mbg_amount,
    deadband_applicable, created_by
  ) VALUES (
    l_rc3, 1, l_item_id, l_unit_id,
    'Slab Bulk',
    'Yes', 12000,
    'No', 'SEED'
  ) RETURNING line_id INTO l_ln3;

  INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to,   slab_rate, created_by) VALUES (l_ln3, 1,     1,  10000, 10,  'SEED');
  INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to,   slab_rate, created_by) VALUES (l_ln3, 2, 10001,  50000,  9,  'SEED');
  INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to,   slab_rate, created_by) VALUES (l_ln3, 3, 50001,   NULL,  8.5,'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc3, 'Apr-2026', 2026, 4, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln3, 1, 'Slab Bulk', 70000, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 3: RC=' || l_rc3 || ' Line=' || l_ln3);

  -- ============================================================
  -- CASE 4a1 — Fixed Amount + Tier Based, From DEADBAND VOLUME
  --
  -- Fixed = 15,000 | Baseline = 4,000 | Upside 10% → 4,400
  --                                   | Downside 5% → 3,800
  -- MBG = 12,000
  --
  -- ARC Tiers (above deadband upper 4,400):
  --   Tier 1: 4,401–4,800  rate 45  (10% change)
  --   Tier 2: 4,801–5,200  rate 40  (20% change)
  --   Tier 3: 5,201+       rate 35  (30% change)
  --
  -- RRC Tiers (below deadband lower 3,800):
  --   Tier 1: 3,600–3,799  rate 47.5  (5%  change)
  --   Tier 2: 3,300–3,599  rate 45    (10% change)
  --   Tier 3: below 3,299  rate 42.5  (15% change)
  --
  -- Calc examples:
  --   Vol 4,000: within band → 15,000
  --   Vol 4,600: 15,000 + 200 × 45                     = 24,000
  --   Vol 4,900: 15,000 + 400 × 45 + 100 × 40          = 37,000
  --   Vol 6,000: 15,000 + 400×45 + 400×40 + 800×35     = 77,000
  --   Vol 3,700: 15,000 − 100 × 47.5 = 10,250 → MBG   = 12,000
  --   Vol 3,500: 15,000 − 200×47.5 − 100×45 = 5,750 → = 12,000
  -- ============================================================
  mk_rc('Case 4a1 — Fixed+Tier Based (Deadband Vol)', l_cust_id, l_rc4a1);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, fixed_amount,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    revenue_calc_from, quarterly_adhoc,
    created_by
  ) VALUES (
    l_rc4a1, 1, l_item_id, l_unit_id,
    'Fixed Amount', 15000,
    'Yes', 12000,
    'Yes', 'Tier Based',
    4000, 10, 5,
    'Deadband Volume', 'No',
    'SEED'
  ) RETURNING line_id INTO l_ln4a1;

  -- ARC tiers
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a1, 'ARC', 1, 'ARC Tier 1', 10, 45,   4401, 4800, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a1, 'ARC', 2, 'ARC Tier 2', 20, 40,   4801, 5200, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a1, 'ARC', 3, 'ARC Tier 3', 30, 35,   5201, NULL, 'SEED');
  -- RRC tiers
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a1, 'RRC', 1, 'RRC Tier 1',  5, 47.5, 3600, 3799, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a1, 'RRC', 2, 'RRC Tier 2', 10, 45,   3300, 3599, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a1, 'RRC', 3, 'RRC Tier 3', 15, 42.5, NULL, 3299, 'SEED');

  -- Within deadband
  mk_calc(l_cust_id, l_proj_id, l_rc4a1, 'May-2026', 2026, 5, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4a1, 1, 'Fixed Amount', 4000, 'SEED');

  -- ARC: vol 4,600 → 24,000
  mk_calc(l_cust_id, l_proj_id, l_rc4a1, 'Jun-2026', 2026, 6, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4a1, 1, 'Fixed Amount', 4600, 'SEED');

  -- RRC: vol 3,700 → MBG 12,000
  mk_calc(l_cust_id, l_proj_id, l_rc4a1, 'Jul-2026', 2026, 7, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4a1, 1, 'Fixed Amount', 3700, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 4a1: RC=' || l_rc4a1 || ' Line=' || l_ln4a1);

  -- ============================================================
  -- CASE 4a2 — Fixed Amount + Tier Based, From BASELINE VOLUME
  --
  -- Same fixed/baseline/MBG as 4a1. Revenue calc starts from baseline (4,000).
  --
  -- ARC Tiers:
  --   Tier 0: 4,001–4,400  rate 50  (10% — within deadband zone, baseline rate)
  --   Tier 1: 4,401–4,800  rate 45  (10%)
  --   Tier 2: 4,801–5,200  rate 40  (20%)
  --   Tier 3: 5,201+       rate 35  (30%)
  --
  -- RRC Tiers:
  --   Tier 0: 3,800–4,000  rate 50   (5%  — within deadband zone)
  --   Tier 1: 3,600–3,799  rate 47.5 (5%)
  --   Tier 2: 3,400–3,599  rate 45   (10%)
  --   Tier 3: below 3,399  rate 42.5 (15%)
  --
  -- Calc examples:
  --   Vol 4,600: 15,000 + 400×50 + 200×45        = 44,000
  --   Vol 4,900: 15,000 + 400×50 + 400×45 + 100×40 = 54,000
  --   Vol 3,700: 15,000 − 200×50 − 100×47.5 → MBG = 12,000
  -- ============================================================
  mk_rc('Case 4a2 — Fixed+Tier Based (Baseline Vol)', l_cust_id, l_rc4a2);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, fixed_amount,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    revenue_calc_from, quarterly_adhoc,
    created_by
  ) VALUES (
    l_rc4a2, 1, l_item_id, l_unit_id,
    'Fixed Amount', 15000,
    'Yes', 12000,
    'Yes', 'Tier Based',
    4000, 10, 5,
    'Baseline Volume', 'No',
    'SEED'
  ) RETURNING line_id INTO l_ln4a2;

  -- ARC tiers (Tier 0 = within deadband, same rate)
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a2, 'ARC', 0, 'ARC Tier 0', 10, 50,   4001, 4400, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a2, 'ARC', 1, 'ARC Tier 1', 10, 45,   4401, 4800, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a2, 'ARC', 2, 'ARC Tier 2', 20, 40,   4801, 5200, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a2, 'ARC', 3, 'ARC Tier 3', 30, 35,   5201, NULL, 'SEED');
  -- RRC tiers (Tier 0 = within deadband, same rate)
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a2, 'RRC', 0, 'RRC Tier 0',  5, 50,   3800, 4000, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a2, 'RRC', 1, 'RRC Tier 1',  5, 47.5, 3600, 3799, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a2, 'RRC', 2, 'RRC Tier 2', 10, 45,   3400, 3599, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln4a2, 'RRC', 3, 'RRC Tier 3', 15, 42.5, NULL, 3399, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc4a2, 'Aug-2026', 2026, 8, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4a2, 1, 'Fixed Amount', 4000, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc4a2, 'Sep-2026', 2026, 9, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4a2, 1, 'Fixed Amount', 4600, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc4a2, 'Oct-2026', 2026, 10, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4a2, 1, 'Fixed Amount', 3700, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 4a2: RC=' || l_rc4a2 || ' Line=' || l_ln4a2);

  -- ============================================================
  -- CASE 4b — Fixed Amount + FLAT Deadband
  --
  -- Rate = 50 | Fixed = 15,000 | Baseline = 4,000
  -- Upside 10% → deadband upper 4,400
  -- Downside 5% → deadband lower 3,800
  -- ARC Unit Rate = 39 (= 50 − 11 adjustment)
  -- RRC Unit Rate = 38 (= 50 − 12 adjustment, applied as credit)
  -- MBG = 12,000
  --
  -- Calc examples:
  --   Vol 4,300 (within band):  billing = 15,000
  --   Vol 4,600 (ARC):          15,000 + (4,600 − 4,400) × 39 = 22,800
  --   Vol 3,500 (RRC):          15,000 − (3,800 − 3,500) × 38 = 3,600 → MBG 12,000
  -- ============================================================
  mk_rc('Case 4b — Fixed+Flat Deadband', l_cust_id, l_rc4b);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, rate, fixed_amount,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    arc_unit_rate, rrc_unit_rate,
    revenue_calc_from, quarterly_adhoc,
    created_by
  ) VALUES (
    l_rc4b, 1, l_item_id, l_unit_id,
    'Fixed Amount', 50, 15000,
    'Yes', 12000,
    'Yes', 'Flat',
    4000, 10, 5,
    39, 38,
    'Deadband Volume', 'No',
    'SEED'
  ) RETURNING line_id INTO l_ln4b;

  mk_calc(l_cust_id, l_proj_id, l_rc4b, 'Nov-2026', 2026, 11, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4b, 1, 'Fixed Amount', 4300, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc4b, 'Dec-2026', 2026, 12, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4b, 1, 'Fixed Amount', 4600, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc4b, 'Jan-2027', 2027, 1, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4b, 1, 'Fixed Amount', 3500, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 4b: RC=' || l_rc4b || ' Line=' || l_ln4b);

  -- ============================================================
  -- CASE 4c — Fixed Amount + TIER RANGE BASED Deadband
  --
  -- Fixed = 15,000 | Baseline = 4,000 | Upside 10% | Downside 5%
  -- MBG = 12,000
  --
  -- Tier Range Based: highest tier reached determines the flat
  -- additional billing (ARC) or credit (RRC).
  --
  -- ARC Tiers:
  --   Tier 1: 4,401–4,800  flat amount   500
  --   Tier 2: 4,801–5,200  flat amount 1,800
  --   Tier 3: 5,201+       flat amount 3,000
  --
  -- RRC Tiers:
  --   Tier 1: 3,600–3,799  flat credit   500
  --   Tier 2: 3,300–3,599  flat credit 1,800
  --   Tier 3: below 3,299  flat credit 3,000
  --
  -- Calc examples:
  --   Vol 4,600: 15,000 + 500         = 15,500
  --   Vol 4,900: 15,000 + 1,800       = 16,800
  --   Vol 6,000: 15,000 + 3,000       = 18,000
  --   Vol 3,700: 15,000 − 500 = 14,500
  --   Vol 3,500: 15,000 − 1,800       = 13,200
  --   Vol 3,000: 15,000 − 3,000 → MBG = 12,000
  -- ============================================================
  mk_rc('Case 4c — Fixed+Tier Range Based Deadband', l_cust_id, l_rc4c);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, fixed_amount,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    revenue_calc_from, quarterly_adhoc,
    created_by
  ) VALUES (
    l_rc4c, 1, l_item_id, l_unit_id,
    'Fixed Amount', 15000,
    'Yes', 12000,
    'Yes', 'Tier Range Based',
    4000, 10, 5,
    'Deadband Volume', 'No',
    'SEED'
  ) RETURNING line_id INTO l_ln4c;

  -- ARC tiers (tier_amount used, not tier_unit_rate)
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln4c, 'ARC', 1, 'ARC Tier 1', 10,  500, 4401, 4800, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln4c, 'ARC', 2, 'ARC Tier 2', 20, 1800, 4801, 5200, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln4c, 'ARC', 3, 'ARC Tier 3', 30, 3000, 5201, NULL, 'SEED');
  -- RRC tiers
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln4c, 'RRC', 1, 'RRC Tier 1',  5,  500, 3600, 3799, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln4c, 'RRC', 2, 'RRC Tier 2', 10, 1800, 3300, 3599, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln4c, 'RRC', 3, 'RRC Tier 3', 15, 3000, NULL, 3299, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc4c, 'Feb-2027', 2027, 2, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4c, 1, 'Fixed Amount', 4000, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc4c, 'Mar-2027', 2027, 3, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4c, 1, 'Fixed Amount', 4600, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc4c, 'Apr-2027', 2027, 4, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln4c, 1, 'Fixed Amount', 3700, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 4c: RC=' || l_rc4c || ' Line=' || l_ln4c);

  -- ============================================================
  -- CASE 5a — Flat Rate + TIER BASED Deadband (Deadband Vol basis)
  --
  -- Rate = 50 | Baseline = 4,000 → baseline cost = 50 × 4,000 = 200,000
  -- Upside 10% → 4,400 | Downside 5% → 3,800 | MBG = 12,000
  --
  -- ARC Tiers (above deadband upper 4,400):
  --   Tier 1: 4,401–4,800  rate 45  (10% change)
  --   Tier 2: 4,801–5,200  rate 40  (20% change)
  --   Tier 3: 5,201+       rate 35  (30% change)
  --
  -- RRC Tiers (below deadband lower 3,800):
  --   Tier 1: 3,600–3,799  rate 47.5 (5%  change)
  --   Tier 2: 3,400–3,599  rate 45   (10% change)
  --   Tier 3: below 3,399  rate 42.5 (15% change)
  --
  -- Calc examples:
  --   Vol 4,600: 200,000 + 200×45                = 209,000
  --   Vol 3,700: 200,000 − 100×47.5              = 195,250
  -- ============================================================
  mk_rc('Case 5a — Flat Rate+Tier Based (Deadband Vol)', l_cust_id, l_rc5a);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, rate,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    revenue_calc_from, quarterly_adhoc,
    created_by
  ) VALUES (
    l_rc5a, 1, l_item_id, l_unit_id,
    'Flat', 50,
    'Yes', 12000,
    'Yes', 'Tier Based',
    4000, 10, 5,
    'Deadband Volume', 'No',
    'SEED'
  ) RETURNING line_id INTO l_ln5a;

  -- ARC tiers
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln5a, 'ARC', 1, 'ARC Tier 1', 10, 45,   4401, 4800, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln5a, 'ARC', 2, 'ARC Tier 2', 20, 40,   4801, 5200, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln5a, 'ARC', 3, 'ARC Tier 3', 30, 35,   5201, NULL, 'SEED');
  -- RRC tiers
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln5a, 'RRC', 1, 'RRC Tier 1',  5, 47.5, 3600, 3799, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln5a, 'RRC', 2, 'RRC Tier 2', 10, 45,   3400, 3599, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_unit_rate, volume_from, volume_to, created_by)
  VALUES (l_ln5a, 'RRC', 3, 'RRC Tier 3', 15, 42.5, NULL, 3399, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc5a, 'May-2027', 2027, 5, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5a, 1, 'Flat', 4000, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc5a, 'Jun-2027', 2027, 6, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5a, 1, 'Flat', 4600, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc5a, 'Jul-2027', 2027, 7, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5a, 1, 'Flat', 3700, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 5a: RC=' || l_rc5a || ' Line=' || l_ln5a);

  -- ============================================================
  -- CASE 5b — Flat Rate + FLAT Deadband
  --
  -- Rate = 50 | Baseline = 4,000 → baseline cost = 200,000
  -- Upside 10% → 4,400 | Downside 5% → 3,800 | MBG = 12,000
  -- ARC Unit Rate = 39  (50 − 11)
  -- RRC Unit Rate = 38  (50 − 12, applied as credit)
  --
  -- Calc examples:
  --   Vol 4,300: within band → 200,000
  --   Vol 4,600: 200,000 + (4,600−4,400)×39     = 207,800
  --   Vol 3,500: 200,000 − (3,800−3,500)×38     = 188,600
  -- ============================================================
  mk_rc('Case 5b — Flat Rate+Flat Deadband', l_cust_id, l_rc5b);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, rate,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    arc_unit_rate, rrc_unit_rate,
    revenue_calc_from, quarterly_adhoc,
    created_by
  ) VALUES (
    l_rc5b, 1, l_item_id, l_unit_id,
    'Flat', 50,
    'Yes', 12000,
    'Yes', 'Flat',
    4000, 10, 5,
    39, 38,
    'Deadband Volume', 'No',
    'SEED'
  ) RETURNING line_id INTO l_ln5b;

  mk_calc(l_cust_id, l_proj_id, l_rc5b, 'Aug-2027', 2027, 8, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5b, 1, 'Flat', 4300, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc5b, 'Sep-2027', 2027, 9, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5b, 1, 'Flat', 4600, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc5b, 'Oct-2027', 2027, 10, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5b, 1, 'Flat', 3500, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 5b: RC=' || l_rc5b || ' Line=' || l_ln5b);

  -- ============================================================
  -- CASE 5c — Flat Rate + TIER RANGE BASED Deadband
  --
  -- Rate = 50 | Baseline = 4,000 → baseline cost = 200,000
  -- Upside 10% → 4,400 | Downside 5% → 3,800 | MBG = 12,000
  --
  -- Same tier range structure as Case 4c.
  -- Tier amounts are the same; baseline cost differs (200,000 vs 15,000).
  --
  -- ARC Tiers:
  --   Tier 1: 4,401–4,800  amount   500
  --   Tier 2: 4,801–5,200  amount 1,800
  --   Tier 3: 5,201+       amount 3,000
  --
  -- RRC Tiers:
  --   Tier 1: 3,600–3,799  credit   500
  --   Tier 2: 3,300–3,599  credit 1,800
  --   Tier 3: below 3,299  credit 3,000
  --
  -- Calc examples:
  --   Vol 4,600: 200,000 + 500         = 200,500
  --   Vol 4,900: 200,000 + 1,800       = 201,800
  --   Vol 3,700: 200,000 − 500         = 199,500
  -- ============================================================
  mk_rc('Case 5c — Flat Rate+Tier Range Based Deadband', l_cust_id, l_rc5c);

  INSERT INTO oc_rc_vol_line (
    rate_card_id, line_no, item_id, unit_id,
    rate_type, rate,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    revenue_calc_from, quarterly_adhoc,
    created_by
  ) VALUES (
    l_rc5c, 1, l_item_id, l_unit_id,
    'Flat', 50,
    'Yes', 12000,
    'Yes', 'Tier Range Based',
    4000, 10, 5,
    'Deadband Volume', 'No',
    'SEED'
  ) RETURNING line_id INTO l_ln5c;

  -- ARC tiers
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln5c, 'ARC', 1, 'ARC Tier 1', 10,  500, 4401, 4800, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln5c, 'ARC', 2, 'ARC Tier 2', 20, 1800, 4801, 5200, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln5c, 'ARC', 3, 'ARC Tier 3', 30, 3000, 5201, NULL, 'SEED');
  -- RRC tiers
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln5c, 'RRC', 1, 'RRC Tier 1',  5,  500, 3600, 3799, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln5c, 'RRC', 2, 'RRC Tier 2', 10, 1800, 3300, 3599, 'SEED');
  INSERT INTO oc_rc_vol_tier (line_id, direction, tier_no, tier_label, unit_rate_change_pct, tier_amount, volume_from, volume_to, created_by)
  VALUES (l_ln5c, 'RRC', 3, 'RRC Tier 3', 15, 3000, NULL, 3299, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc5c, 'Nov-2027', 2027, 11, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5c, 1, 'Flat', 4000, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc5c, 'Dec-2027', 2027, 12, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5c, 1, 'Flat', 4600, 'SEED');

  mk_calc(l_cust_id, l_proj_id, l_rc5c, 'Jan-2028', 2028, 1, l_calc);
  INSERT INTO oc_revenue_calc_line (calc_id, rate_card_line_id, line_no, rate_type, accrued_volume, created_by)
  VALUES (l_calc, l_ln5c, 1, 'Flat', 3700, 'SEED');

  DBMS_OUTPUT.PUT_LINE('Case 5c: RC=' || l_rc5c || ' Line=' || l_ln5c);

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('>> All volume billing test scenarios inserted successfully.');

EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
    RAISE;
END;
/

-- ── Verification query ────────────────────────────────────────
PROMPT
PROMPT ── Rate Cards created ──────────────────────────────────
SELECT rc.rate_card_id, rc.opportunity_name,
       l.rate_type, l.deadband_applicable, l.deadband_type,
       l.revenue_calc_from, l.baseline_volume,
       l.upside_pct, l.downside_pct
  FROM oc_rate_card rc
  JOIN oc_rc_vol_line l ON l.rate_card_id = rc.rate_card_id
 WHERE rc.created_by = 'SEED'
   AND rc.opportunity_name LIKE 'Case %'
 ORDER BY rc.rate_card_id;

PROMPT
PROMPT ── Revenue Calcs created ────────────────────────────────
SELECT c.calc_id, rc.opportunity_name, c.period_label,
       cl.accrued_volume
  FROM oc_revenue_calc c
  JOIN oc_rate_card rc  ON rc.rate_card_id   = c.rate_card_id
  JOIN oc_revenue_calc_line cl ON cl.calc_id = c.calc_id
 WHERE c.created_by = 'SEED'
   AND rc.opportunity_name LIKE 'Case %'
 ORDER BY c.calc_id;

PROMPT
PROMPT ── Tier counts per line ─────────────────────────────────
SELECT l.line_id, rc.opportunity_name,
       COUNT(CASE WHEN t.direction = 'ARC' THEN 1 END) arc_tiers,
       COUNT(CASE WHEN t.direction = 'RRC' THEN 1 END) rrc_tiers
  FROM oc_rate_card rc
  JOIN oc_rc_vol_line l  ON l.rate_card_id = rc.rate_card_id
  LEFT JOIN oc_rc_vol_tier t ON t.line_id  = l.line_id
 WHERE rc.opportunity_name LIKE 'Case %'
 GROUP BY l.line_id, rc.opportunity_name
 ORDER BY l.line_id;

PROMPT >> migrations/16_vol_billing_test_scenarios.sql complete.

-- ============================================================
-- SOURCE: migrations/17_vol_billing_test_patch.sql
-- ============================================================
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

-- ============================================================
-- SOURCE: migrations/18_vol_billing_test_patch2.sql
-- ============================================================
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

-- ============================================================
-- SOURCE: migrations/19_vol_billing_estimations.sql
-- ============================================================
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
