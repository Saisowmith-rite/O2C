--==============================================================
-- core/05_pkg_calc.sql
-- O2C Platform — Revenue Calculation Engine PKG_OC_CALC
--
-- Implements all 10 Volume Billing cases:
--   Case 1  (RULE-VB-C01)  Flat, no deadband
--   Case 2  (RULE-VB-C02)  Slab Incremental, no deadband
--   Case 3  (RULE-VB-C03)  Slab Bulk, no deadband
--   Case 4a (RULE-VB-C04)  Fixed Amount + Tier Based deadband
--   Case 4b (RULE-VB-C05)  Fixed Amount + Flat deadband
--   Case 4c (RULE-VB-C06)  Fixed Amount + No deadband
--   Case 5a (RULE-VB-C07)  Flat + Tier Based deadband
--   Case 5b (RULE-VB-C08)  Flat + Flat deadband
--   Case 5c (RULE-VB-C09)  Flat + Tier Range deadband
--   MBG    (RULE-VB-C10)  Minimum Business Guarantee floor (all cases)
--
-- REVENUE_CALC_FROM: when tiers are defined, controls whether tier offsets
--   are measured from the deadband boundary ('Deadband', default) or from
--   the baseline volume ('Baseline').  Tier volume_from/volume_to are
--   1-based relative offsets from the reference point.
--
-- QUARTERLY_ADHOC: when 'Yes', deadband evaluation uses the quarterly
--   aggregate volume across all calcs for the same project / line in the
--   same calendar quarter.  Base billing for Flat-rate lines still uses
--   the quarterly aggregate (the calling layer receives the quarterly
--   figure and amortizes as needed).
--
-- Dispatch references oc_rc_vol_line / oc_rc_vol_slab / oc_rc_vol_tier.
--
-- Depends on: core/03_revenue_tables.sql, models/volume/01_tables.sql
--==============================================================
SET DEFINE OFF

CREATE OR REPLACE PACKAGE pkg_oc_calc AS

  TYPE t_slab IS RECORD (
    slab_no     NUMBER,
    volume_from NUMBER,
    volume_to   NUMBER,
    slab_rate   NUMBER
  );
  TYPE t_slab_tab IS TABLE OF t_slab INDEX BY PLS_INTEGER;

  TYPE t_tier IS RECORD (
    direction             VARCHAR2(3),
    tier_no               NUMBER,
    tier_label            VARCHAR2(50),
    volume_from           NUMBER,
    volume_to             NUMBER,
    unit_rate_change_pct  NUMBER,
    tier_unit_rate        NUMBER,
    tier_amount           NUMBER
  );
  TYPE t_tier_tab IS TABLE OF t_tier INDEX BY PLS_INTEGER;

  TYPE t_result IS RECORD (
    calculated_revenue    NUMBER,
    final_billing_amount  NUMBER,
    mbg_override_flag     VARCHAR2(1),
    zone_label            VARCHAR2(80),
    breakdown             VARCHAR2(4000)
  );

  -- Case 1: Flat, no deadband
  FUNCTION compute_flat(
    p_volume          NUMBER,
    p_rate            NUMBER,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  -- Case 2: Slab Incremental
  FUNCTION compute_slab_incr(
    p_volume          NUMBER,
    p_slabs           t_slab_tab,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  -- Case 3: Slab Bulk
  FUNCTION compute_slab_bulk(
    p_volume          NUMBER,
    p_slabs           t_slab_tab,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  -- Case 4c: Fixed Amount, no deadband
  FUNCTION compute_fixed_no_db(
    p_volume          NUMBER,
    p_fixed           NUMBER,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  -- Case 4b: Fixed Amount + Flat deadband
  FUNCTION compute_fixed_flat_db(
    p_volume          NUMBER,
    p_fixed           NUMBER,
    p_baseline        NUMBER,
    p_up_pct          NUMBER,
    p_dn_pct          NUMBER,
    p_arc_rate        NUMBER,
    p_rrc_rate        NUMBER,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  -- Cases 4a / (4a range-based): Fixed Amount + Tier deadband.
  -- p_revenue_calc_from: 'Deadband' (default) = tier offsets measured from
  --   the deadband boundary; 'Baseline' = measured from baseline volume.
  FUNCTION compute_fixed_tier_db(
    p_volume              NUMBER,
    p_fixed               NUMBER,
    p_baseline            NUMBER,
    p_up_pct              NUMBER,
    p_dn_pct              NUMBER,
    p_tiers               t_tier_tab,
    p_range_based         VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from   VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable      VARCHAR2 DEFAULT 'No',
    p_mbg                 NUMBER   DEFAULT NULL
  ) RETURN t_result;

  -- Case 5b: Flat Rate + Flat deadband
  -- p_revenue_calc_from: 'Baseline Volume' → base = baseline×rate; else base = volume×rate
  FUNCTION compute_flat_flat_db(
    p_volume              NUMBER,
    p_rate                NUMBER,
    p_baseline            NUMBER,
    p_up_pct              NUMBER,
    p_dn_pct              NUMBER,
    p_arc_rate            NUMBER,
    p_rrc_rate            NUMBER,
    p_revenue_calc_from   VARCHAR2 DEFAULT 'Entered Volume',
    p_mbg_applicable      VARCHAR2 DEFAULT 'No',
    p_mbg                 NUMBER   DEFAULT NULL
  ) RETURN t_result;

  -- Cases 5a / 5c: Flat Rate + Tier deadband (5c = range-based).
  -- p_revenue_calc_from: same semantics as compute_fixed_tier_db.
  FUNCTION compute_flat_tier_db(
    p_volume              NUMBER,
    p_rate                NUMBER,
    p_baseline            NUMBER,
    p_up_pct              NUMBER,
    p_dn_pct              NUMBER,
    p_tiers               t_tier_tab,
    p_range_based         VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from   VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable      VARCHAR2 DEFAULT 'No',
    p_mbg                 NUMBER   DEFAULT NULL
  ) RETURN t_result;

  PROCEDURE compute_line (p_calc_line_id IN NUMBER);
  PROCEDURE compute_calc (p_calc_id      IN NUMBER);
  PROCEDURE self_test;

END pkg_oc_calc;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_oc_calc AS

  -- Apply MBG floor and set override flag.
  PROCEDURE apply_mbg (
    p_calc_rev       IN  NUMBER,
    p_mbg_applicable IN  VARCHAR2,
    p_mbg            IN  NUMBER,
    x_final          OUT NUMBER,
    x_override       OUT VARCHAR2
  ) IS
  BEGIN
    IF p_mbg_applicable = 'Yes' AND p_mbg IS NOT NULL AND p_calc_rev < p_mbg THEN
      x_final    := p_mbg;
      x_override := 'Y';
    ELSE
      x_final    := p_calc_rev;
      x_override := 'N';
    END IF;
  END apply_mbg;

  -- ---------------------------------------------------------------
  -- Case 1 — Flat Rate, no deadband
  -- ---------------------------------------------------------------
  FUNCTION compute_flat (
    p_volume NUMBER, p_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r t_result;
  BEGIN
    r.calculated_revenue := ROUND(p_volume * p_rate, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Flat';
    r.breakdown  := p_volume || ' x ' || p_rate || ' = ' || r.calculated_revenue;
    RETURN r;
  END compute_flat;

  -- ---------------------------------------------------------------
  -- Case 2 — Slab Incremental
  -- ---------------------------------------------------------------
  FUNCTION compute_slab_incr (
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r          t_result;
    v_running  NUMBER := 0;
    v_units    NUMBER;
    v_slab_rev NUMBER;
    v_eff_to   NUMBER;
    v_bd       VARCHAR2(4000);
    i          PLS_INTEGER;
  BEGIN
    i := p_slabs.FIRST;
    WHILE i IS NOT NULL LOOP
      EXIT WHEN p_volume < p_slabs(i).volume_from;
      v_eff_to := NVL(p_slabs(i).volume_to, p_volume);
      v_units  := LEAST(p_volume, v_eff_to) - p_slabs(i).volume_from + 1;
      IF v_units > 0 THEN
        v_slab_rev := ROUND(v_units * p_slabs(i).slab_rate, 2);
        v_running  := v_running + v_slab_rev;
        v_bd := v_bd || 'Slab '|| p_slabs(i).slab_no ||': '||
                v_units ||' x '|| p_slabs(i).slab_rate ||' = '|| v_slab_rev || CHR(10);
      END IF;
      i := p_slabs.NEXT(i);
    END LOOP;
    r.calculated_revenue := v_running;
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Slab Incremental';
    r.breakdown  := v_bd || 'Total = ' || r.calculated_revenue;
    RETURN r;
  END compute_slab_incr;

  -- ---------------------------------------------------------------
  -- Case 3 — Slab Bulk
  -- ---------------------------------------------------------------
  FUNCTION compute_slab_bulk (
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r      t_result;
    v_rate NUMBER;
    i      PLS_INTEGER;
  BEGIN
    i := p_slabs.FIRST;
    WHILE i IS NOT NULL LOOP
      IF p_volume >= p_slabs(i).volume_from
         AND (p_slabs(i).volume_to IS NULL OR p_volume <= p_slabs(i).volume_to) THEN
        v_rate := p_slabs(i).slab_rate;
        EXIT;
      END IF;
      i := p_slabs.NEXT(i);
    END LOOP;
    r.calculated_revenue := ROUND(p_volume * v_rate, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Slab Bulk';
    r.breakdown  := p_volume || ' x ' || v_rate || ' = ' || r.calculated_revenue;
    RETURN r;
  END compute_slab_bulk;

  -- ---------------------------------------------------------------
  -- Case 4c — Fixed Amount, no deadband
  -- ---------------------------------------------------------------
  FUNCTION compute_fixed_no_db (
    p_volume NUMBER, p_fixed NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r t_result;
  BEGIN
    r.calculated_revenue := ROUND(p_fixed, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Fixed';
    r.breakdown  := 'Fixed amount = ' || p_fixed;
    RETURN r;
  END compute_fixed_no_db;

  -- ---------------------------------------------------------------
  -- Case 4b — Fixed Amount + Flat deadband
  -- ---------------------------------------------------------------
  FUNCTION compute_fixed_flat_db (
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_arc_rate NUMBER, p_rrc_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r     t_result;
    v_up  NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo  NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_adj NUMBER := 0;
  BEGIN
    IF p_volume > v_up THEN
      v_adj := ROUND((p_volume - v_up) * NVL(p_arc_rate,0), 2);
      r.zone_label := 'ARC';
      r.breakdown  := 'Fixed '|| p_fixed ||' + ARC('|| (p_volume - v_up) ||' x '|| p_arc_rate ||')';
    ELSIF p_volume < v_lo THEN
      v_adj := -ROUND((v_lo - p_volume) * NVL(p_rrc_rate,0), 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Fixed '|| p_fixed ||' - RRC('|| (v_lo - p_volume) ||' x '|| p_rrc_rate ||')';
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := 'Within deadband ['||v_lo||', '||v_up||'] => fixed';
    END IF;
    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_fixed_flat_db;

  -- ---------------------------------------------------------------
  -- Cases 4a / 4a-range — Fixed Amount + Tier deadband
  --
  -- Tier volume_from / volume_to are 1-based relative offsets from the
  -- reference point determined by p_revenue_calc_from:
  --   'Deadband' (default) : ARC ref = upper boundary, RRC ref = lower boundary
  --   'Baseline'           : both ARC and RRC ref = baseline volume
  -- ---------------------------------------------------------------
  FUNCTION compute_fixed_tier_db (
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_tiers t_tier_tab, p_range_based VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r          t_result;
    v_up       NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo       NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_ref_arc  NUMBER;
    v_ref_rrc  NUMBER;
    v_offset   NUMBER;
    v_adj      NUMBER := 0;
    v_units    NUMBER;
    v_eff_to   NUMBER;
    v_tier_rev NUMBER;
    v_bd       VARCHAR2(4000);
    i          PLS_INTEGER;
    v_is_arc   BOOLEAN;
  BEGIN
    IF p_volume > v_up THEN
      v_is_arc := TRUE;  r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN
      v_is_arc := FALSE; r.zone_label := 'RRC';
    ELSE
      r.zone_label := 'Within Band';
      r.calculated_revenue := ROUND(p_fixed, 2);
      apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
                r.final_billing_amount, r.mbg_override_flag);
      r.breakdown := 'Within deadband ['||v_lo||', '||v_up||'] => fixed '|| p_fixed;
      RETURN r;
    END IF;

    -- Reference point for tier offset counting
    IF p_revenue_calc_from = 'Baseline' THEN
      v_ref_arc := p_baseline;
      v_ref_rrc := p_baseline;
    ELSE
      v_ref_arc := v_up;
      v_ref_rrc := v_lo;
    END IF;

    v_offset := CASE WHEN v_is_arc THEN p_volume - v_ref_arc
                                   ELSE v_ref_rrc - p_volume END;

    i := p_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND p_tiers(i).direction = 'ARC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, v_offset);
        IF v_offset >= NVL(p_tiers(i).volume_from, 1) THEN
          v_units := LEAST(v_offset, v_eff_to) - NVL(p_tiers(i).volume_from, 1) + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based = 'Y'
                               THEN ROUND(p_tiers(i).tier_amount, 2)
                               ELSE ROUND(v_units * p_tiers(i).tier_unit_rate, 2) END;
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd || p_tiers(i).tier_label||': '|| v_units ||' x '||
                     NVL(p_tiers(i).tier_unit_rate, p_tiers(i).tier_amount)||' = +'|| v_tier_rev || CHR(10);
            IF p_tiers(i).volume_to IS NULL THEN EXIT; END IF;
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND p_tiers(i).direction = 'RRC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, v_offset);
        IF v_offset >= NVL(p_tiers(i).volume_from, 1) THEN
          v_units := LEAST(v_offset, v_eff_to) - NVL(p_tiers(i).volume_from, 1) + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based = 'Y'
                               THEN ROUND(p_tiers(i).tier_amount, 2)
                               ELSE ROUND(v_units * p_tiers(i).tier_unit_rate, 2) END;
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd || p_tiers(i).tier_label||': '|| v_units ||' x '||
                     NVL(p_tiers(i).tier_unit_rate, p_tiers(i).tier_amount)||' = -'|| v_tier_rev || CHR(10);
            IF p_tiers(i).volume_to IS NULL THEN EXIT; END IF;
          END IF;
        END IF;
      END IF;
      i := p_tiers.NEXT(i);
    END LOOP;

    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Fixed '|| p_fixed ||' (ref='|| p_revenue_calc_from ||
                   ', offset='|| v_offset ||')' || CHR(10) || v_bd ||
                   'Total = '|| r.calculated_revenue;
    RETURN r;
  END compute_fixed_tier_db;

  -- ---------------------------------------------------------------
  -- Case 5b — Flat Rate + Flat deadband
  --
  -- p_revenue_calc_from = 'Baseline Volume': base = baseline × rate (take-or-pay)
  -- otherwise: base = volume × rate
  -- ARC: base + (volume above upper boundary) × p_arc_rate
  -- RRC: base - (shortfall below lower boundary) × p_rrc_rate
  -- ---------------------------------------------------------------
  FUNCTION compute_flat_flat_db (
    p_volume NUMBER, p_rate NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_arc_rate NUMBER, p_rrc_rate NUMBER,
    p_revenue_calc_from VARCHAR2 DEFAULT 'Entered Volume',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r      t_result;
    v_up   NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo   NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_base NUMBER := ROUND(
      CASE WHEN p_revenue_calc_from = 'Baseline Volume'
           THEN p_baseline * p_rate
           ELSE p_volume  * p_rate
      END, 2);
    v_adj  NUMBER := 0;
  BEGIN
    IF p_volume > v_up THEN
      v_adj := ROUND((p_volume - v_up) * NVL(p_arc_rate,0), 2);
      r.zone_label := 'ARC';
      r.breakdown  := 'Base('|| p_volume ||' x '|| p_rate ||')='|| v_base ||
                      ' + ARC('|| (p_volume - v_up) ||' x '|| p_arc_rate ||')='|| v_adj;
    ELSIF p_volume < v_lo THEN
      v_adj := -ROUND((v_lo - p_volume) * NVL(p_rrc_rate,0), 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Base('|| p_volume ||' x '|| p_rate ||')='|| v_base ||
                      ' - RRC('|| (v_lo - p_volume) ||' x '|| p_rrc_rate ||')='|| ABS(v_adj);
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := p_volume ||' x '|| p_rate ||' = '|| v_base ||
                      ' [within band '||v_lo||'-'||v_up||']';
    END IF;
    r.calculated_revenue := ROUND(v_base + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_flat_flat_db;

  -- ---------------------------------------------------------------
  -- Cases 5a / 5c — Flat Rate + Tier deadband (5c = range-based)
  --
  -- Base billing = p_volume × p_rate for all zones.
  -- ARC/RRC tier adjustments added on top of base.
  -- Tier offsets are relative (1-based) from reference point:
  --   p_revenue_calc_from='Deadband' → ARC ref=upper boundary, RRC ref=lower
  --   p_revenue_calc_from='Baseline' → both ref=baseline
  -- ---------------------------------------------------------------
  FUNCTION compute_flat_tier_db (
    p_volume NUMBER, p_rate NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_tiers t_tier_tab, p_range_based VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r          t_result;
    v_up       NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo       NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_ref_arc  NUMBER;
    v_ref_rrc  NUMBER;
    v_offset   NUMBER;
    v_adj      NUMBER := 0;
    v_units    NUMBER;
    v_eff_to   NUMBER;
    v_tier_rev NUMBER;
    v_bd       VARCHAR2(4000);
    v_base     NUMBER := ROUND(p_volume * p_rate, 2);
    i          PLS_INTEGER;
    v_is_arc   BOOLEAN;
  BEGIN
    IF p_volume > v_up THEN
      v_is_arc := TRUE;  r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN
      v_is_arc := FALSE; r.zone_label := 'RRC';
    ELSE
      r.zone_label := 'Within Band';
      r.calculated_revenue := v_base;
      apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
                r.final_billing_amount, r.mbg_override_flag);
      r.breakdown := p_volume ||' x '|| p_rate ||' = '|| v_base ||
                     ' [within band '||v_lo||'-'||v_up||']';
      RETURN r;
    END IF;

    IF p_revenue_calc_from = 'Baseline' THEN
      v_ref_arc := p_baseline;
      v_ref_rrc := p_baseline;
    ELSE
      v_ref_arc := v_up;
      v_ref_rrc := v_lo;
    END IF;

    v_offset := CASE WHEN v_is_arc THEN p_volume - v_ref_arc
                                   ELSE v_ref_rrc - p_volume END;

    i := p_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND p_tiers(i).direction = 'ARC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, v_offset);
        IF v_offset >= NVL(p_tiers(i).volume_from, 1) THEN
          v_units := LEAST(v_offset, v_eff_to) - NVL(p_tiers(i).volume_from, 1) + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based = 'Y'
                               THEN ROUND(p_tiers(i).tier_amount, 2)
                               ELSE ROUND(v_units * p_tiers(i).tier_unit_rate, 2) END;
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd || p_tiers(i).tier_label||': '|| v_units ||' x '||
                     NVL(p_tiers(i).tier_unit_rate, p_tiers(i).tier_amount)||' = +'|| v_tier_rev || CHR(10);
            IF p_tiers(i).volume_to IS NULL THEN EXIT; END IF;
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND p_tiers(i).direction = 'RRC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, v_offset);
        IF v_offset >= NVL(p_tiers(i).volume_from, 1) THEN
          v_units := LEAST(v_offset, v_eff_to) - NVL(p_tiers(i).volume_from, 1) + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based = 'Y'
                               THEN ROUND(p_tiers(i).tier_amount, 2)
                               ELSE ROUND(v_units * p_tiers(i).tier_unit_rate, 2) END;
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd || p_tiers(i).tier_label||': '|| v_units ||' x '||
                     NVL(p_tiers(i).tier_unit_rate, p_tiers(i).tier_amount)||' = -'|| v_tier_rev || CHR(10);
            IF p_tiers(i).volume_to IS NULL THEN EXIT; END IF;
          END IF;
        END IF;
      END IF;
      i := p_tiers.NEXT(i);
    END LOOP;

    r.calculated_revenue := ROUND(v_base + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Base('|| p_volume ||' x '|| p_rate ||')='|| v_base ||
                   ' (ref='|| p_revenue_calc_from ||', offset='|| v_offset ||')' ||
                   CHR(10) || v_bd || 'Total = '|| r.calculated_revenue;
    RETURN r;
  END compute_flat_tier_db;


  -- ---------------------------------------------------------------
  -- compute_line — dispatch one revenue calc line
  --
  -- Handles QUARTERLY_ADHOC: when 'Yes', the evaluation volume is the
  -- quarterly aggregate (same project + rate card line, same calendar
  -- quarter).  This replaces the per-line accrued_volume for BOTH the
  -- deadband check and base billing.  The caller receives the quarterly
  -- total; amortization across months is handled at the application layer.
  -- ---------------------------------------------------------------
  PROCEDURE compute_line (p_calc_line_id IN NUMBER) IS
    v_rc_line  oc_rc_vol_line%ROWTYPE;
    v_cl       oc_revenue_calc_line%ROWTYPE;
    v_slabs    t_slab_tab;
    v_tiers    t_tier_tab;
    v_res      t_result;
    v_i        PLS_INTEGER := 0;
    v_eval_vol NUMBER;  -- volume used for all computations
  BEGIN
    SELECT * INTO v_cl      FROM oc_revenue_calc_line WHERE line_id = p_calc_line_id;
    SELECT * INTO v_rc_line FROM oc_rc_vol_line        WHERE line_id = v_cl.rate_card_line_id;

    -- Default: use monthly accrued volume
    v_eval_vol := v_cl.accrued_volume;

    -- Quarterly adhoc: replace with quarter aggregate for deadband + base
    IF v_rc_line.quarterly_adhoc = 'Yes' THEN
      DECLARE
        v_cy  NUMBER;
        v_cm  NUMBER;
        v_pid NUMBER;
      BEGIN
        SELECT period_year, period_month, project_id
          INTO v_cy, v_cm, v_pid
          FROM oc_revenue_calc
         WHERE calc_id = v_cl.calc_id;
        SELECT NVL(SUM(cl2.accrued_volume), 0)
          INTO v_eval_vol
          FROM oc_revenue_calc_line cl2
          JOIN oc_revenue_calc      c2  ON cl2.calc_id = c2.calc_id
         WHERE cl2.rate_card_line_id = v_cl.rate_card_line_id
           AND c2.project_id         = v_pid
           AND c2.period_year        = v_cy
           AND CEIL(c2.period_month / 3) = CEIL(v_cm / 3);
      END;
    END IF;

    -- Persist boundary columns for UI display
    IF v_rc_line.deadband_applicable = 'Yes' THEN
      UPDATE oc_revenue_calc_line
         SET upper_boundary = v_rc_line.baseline_volume * (1 + NVL(v_rc_line.upside_pct,0)/100),
             lower_boundary = v_rc_line.baseline_volume * (1 - NVL(v_rc_line.downside_pct,0)/100)
       WHERE line_id = p_calc_line_id;
    END IF;

    IF v_rc_line.rate_type = 'Flat' THEN
      -- Cases 1, 5a, 5b, 5c
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        -- Case 1
        v_res := compute_flat(v_eval_vol, v_rc_line.rate,
                              v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        -- Case 5b
        v_res := compute_flat_flat_db(
          v_eval_vol, v_rc_line.rate, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          NVL(v_rc_line.revenue_calc_from, 'Entered Volume'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSE
        -- Cases 5a (Tier Based) and 5c (Tier Range Based)
        FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                         unit_rate_change_pct, tier_unit_rate, tier_amount
                    FROM oc_rc_vol_tier WHERE line_id = v_rc_line.line_id
                   ORDER BY direction, tier_no) LOOP
          v_i := v_i + 1;
          v_tiers(v_i).direction            := t.direction;
          v_tiers(v_i).tier_no              := t.tier_no;
          v_tiers(v_i).tier_label           := t.tier_label;
          v_tiers(v_i).volume_from          := t.volume_from;
          v_tiers(v_i).volume_to            := t.volume_to;
          v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
          v_tiers(v_i).tier_unit_rate       := t.tier_unit_rate;
          v_tiers(v_i).tier_amount          := t.tier_amount;
        END LOOP;
        v_res := compute_flat_tier_db(
          v_eval_vol, v_rc_line.rate, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
          CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      END IF;

    ELSIF v_rc_line.rate_type = 'Slab Incremental' THEN
      -- Case 2
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no     := s.slab_no;
        v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to   := s.volume_to;
        v_slabs(v_i).slab_rate   := s.slab_rate;
      END LOOP;
      v_res := compute_slab_incr(v_eval_vol, v_slabs,
                                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Slab Bulk' THEN
      -- Case 3
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no     := s.slab_no;
        v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to   := s.volume_to;
        v_slabs(v_i).slab_rate   := s.slab_rate;
      END LOOP;
      v_res := compute_slab_bulk(v_eval_vol, v_slabs,
                                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Fixed Amount' THEN
      -- Cases 4a, 4b, 4c
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        -- Case 4c
        v_res := compute_fixed_no_db(v_eval_vol, v_rc_line.fixed_amount,
                                     v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        -- Case 4b
        v_res := compute_fixed_flat_db(
          v_eval_vol, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSE
        -- Cases 4a (Tier Based) and 4a-range (Tier Range Based)
        FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                         unit_rate_change_pct, tier_unit_rate, tier_amount
                    FROM oc_rc_vol_tier WHERE line_id = v_rc_line.line_id
                   ORDER BY direction, tier_no) LOOP
          v_i := v_i + 1;
          v_tiers(v_i).direction            := t.direction;
          v_tiers(v_i).tier_no              := t.tier_no;
          v_tiers(v_i).tier_label           := t.tier_label;
          v_tiers(v_i).volume_from          := t.volume_from;
          v_tiers(v_i).volume_to            := t.volume_to;
          v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
          v_tiers(v_i).tier_unit_rate       := t.tier_unit_rate;
          v_tiers(v_i).tier_amount          := t.tier_amount;
        END LOOP;
        v_res := compute_fixed_tier_db(
          v_eval_vol, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
          CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      END IF;
    END IF;

    UPDATE oc_revenue_calc_line
       SET calculated_revenue   = v_res.calculated_revenue,
           final_billing_amount = v_res.final_billing_amount,
           mbg_override_flag    = v_res.mbg_override_flag,
           zone_label           = v_res.zone_label,
           breakdown_json       = v_res.breakdown
     WHERE line_id = p_calc_line_id;
  END compute_line;

  PROCEDURE compute_calc (p_calc_id IN NUMBER) IS
    v_total_calc  NUMBER := 0;
    v_total_final NUMBER := 0;
  BEGIN
    FOR l IN (SELECT line_id FROM oc_revenue_calc_line WHERE calc_id = p_calc_id) LOOP
      compute_line(l.line_id);
    END LOOP;
    SELECT NVL(SUM(calculated_revenue),0), NVL(SUM(final_billing_amount),0)
      INTO v_total_calc, v_total_final
      FROM oc_revenue_calc_line WHERE calc_id = p_calc_id;
    UPDATE oc_revenue_calc
       SET total_calc_revenue  = v_total_calc,
           total_final_billing = v_total_final,
           updated_on          = SYSTIMESTAMP
     WHERE calc_id = p_calc_id;
  END compute_calc;

  -- ---------------------------------------------------------------
  -- self_test — in-memory unit tests, no DB rows required
  -- ---------------------------------------------------------------
  PROCEDURE self_test IS
    v_pass  PLS_INTEGER := 0;
    v_fail  PLS_INTEGER := 0;
    v_r     t_result;
    v_slabs t_slab_tab;
    v_tiers t_tier_tab;

    PROCEDURE assert_eq(p_name VARCHAR2, p_got NUMBER, p_exp NUMBER) IS
    BEGIN
      IF ROUND(p_got,2) = ROUND(p_exp,2) THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('  PASS  '|| RPAD(p_name,50) ||' = '|| p_got);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('  FAIL  '|| RPAD(p_name,50) ||' got '|| p_got ||' expected '|| p_exp);
      END IF;
    END;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('PKG_OC_CALC -- self-test');
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');

    -- ---- Case 1: Flat ----
    DBMS_OUTPUT.PUT_LINE('Case 1: Flat');
    v_r := compute_flat(500,  12, 'Yes', 12000);
    assert_eq('Flat V=500  MBG=12000 (MBG kicks in)',   v_r.final_billing_amount, 12000);
    v_r := compute_flat(1500, 12, 'Yes', 12000);
    assert_eq('Flat V=1500 MBG=12000 (above MBG)',      v_r.final_billing_amount, 18000);

    -- ---- Cases 2 & 3: Slab ----
    DBMS_OUTPUT.PUT_LINE('Cases 2 & 3: Slabs');
    v_slabs.DELETE;
    v_slabs(1).slab_no:=1; v_slabs(1).volume_from:=1;     v_slabs(1).volume_to:=10000; v_slabs(1).slab_rate:=10;
    v_slabs(2).slab_no:=2; v_slabs(2).volume_from:=10001; v_slabs(2).volume_to:=50000; v_slabs(2).slab_rate:=9;
    v_slabs(3).slab_no:=3; v_slabs(3).volume_from:=50001; v_slabs(3).volume_to:=NULL;  v_slabs(3).slab_rate:=8.5;
    -- SlabIncr: (10000×10)+(40000×9)+(20000×8.5) = 100000+360000+170000 = 630000
    v_r := compute_slab_incr(70000, v_slabs, 'Yes', 12000);
    assert_eq('SlabIncr V=70000',                        v_r.final_billing_amount, 630000);
    -- SlabBulk: 70000 × 8.5 = 595000
    v_r := compute_slab_bulk(70000, v_slabs, 'Yes', 12000);
    assert_eq('SlabBulk V=70000',                        v_r.final_billing_amount, 595000);

    -- ---- Case 5b: Flat + Flat deadband ----
    -- baseline=10000, up=10%, dn=10% → v_up=11000, v_lo=9000
    -- rate=5, arc_rate=2, rrc_rate=1
    DBMS_OUTPUT.PUT_LINE('Case 5b: Flat + Flat deadband');
    -- Within band: 10500×5 = 52500
    v_r := compute_flat_flat_db(10500, 5, 10000, 10, 10, 2, 1);
    assert_eq('5b Within band V=10500',                  v_r.final_billing_amount, 52500);
    -- ARC: base=12000×5=60000, ARC=(12000-11000)×2=2000, total=62000
    v_r := compute_flat_flat_db(12000, 5, 10000, 10, 10, 2, 1);
    assert_eq('5b ARC V=12000 (excess 1000)',             v_r.final_billing_amount, 62000);
    -- RRC: base=8000×5=40000, RRC=(9000-8000)×1=1000, total=39000
    v_r := compute_flat_flat_db(8000,  5, 10000, 10, 10, 2, 1);
    assert_eq('5b RRC V=8000  (shortfall 1000)',          v_r.final_billing_amount, 39000);
    -- MBG: volume=500, base=2500, MBG=5000 → MBG overrides
    v_r := compute_flat_flat_db(500,   5, 10000, 10, 10, 2, 1, 'Yes', 5000);
    assert_eq('5b RRC + MBG override V=500',              v_r.final_billing_amount, 5000);

    -- ---- Case 5a: Flat + Tier deadband (Deadband calc from) ----
    -- baseline=100000, up=5%, dn=5% → v_up=105000, v_lo=95000, rate=0.10
    -- ARC Tier 1: offset [1,5000] at 0.05/unit
    -- ARC Tier 2: offset [5001,NULL] at 0.03/unit
    DBMS_OUTPUT.PUT_LINE('Case 5a: Flat + Tier deadband (ref=Deadband)');
    v_tiers.DELETE;
    v_tiers(1).direction:='ARC'; v_tiers(1).tier_no:=1; v_tiers(1).tier_label:='Tier 1';
    v_tiers(1).volume_from:=1;    v_tiers(1).volume_to:=5000;  v_tiers(1).tier_unit_rate:=0.05;
    v_tiers(1).unit_rate_change_pct:=NULL; v_tiers(1).tier_amount:=NULL;
    v_tiers(2).direction:='ARC'; v_tiers(2).tier_no:=2; v_tiers(2).tier_label:='Tier 2';
    v_tiers(2).volume_from:=5001; v_tiers(2).volume_to:=NULL;  v_tiers(2).tier_unit_rate:=0.03;
    v_tiers(2).unit_rate_change_pct:=NULL; v_tiers(2).tier_amount:=NULL;
    -- ARC: vol=108000, offset=3000 above v_up=105000
    -- base=108000×0.10=10800, Tier1: min(3000,5000)-1+1=3000 × 0.05=150, total=10950
    v_r := compute_flat_tier_db(108000, 0.10, 100000, 5, 5, v_tiers, 'N', 'Deadband');
    assert_eq('5a ARC V=108000 (offset=3000 from DB)',   v_r.final_billing_amount, 10950);
    -- ARC: vol=112000, offset=7000 above v_up=105000
    -- base=112000×0.10=11200
    -- Tier1: min(7000,5000)-1+1=5000 × 0.05=250
    -- Tier2: min(7000,NULL)-5001+1=2000 × 0.03=60, total=11510
    v_r := compute_flat_tier_db(112000, 0.10, 100000, 5, 5, v_tiers, 'N', 'Deadband');
    assert_eq('5a ARC V=112000 (offset=7000 cross-tier)', v_r.final_billing_amount, 11510);

    -- ---- REVENUE_CALC_FROM=Baseline vs Deadband (Case 4a) ----
    -- baseline=100000, up=5%, dn=5% → v_up=105000, v_lo=95000, fixed=50000
    -- ARC Tier: offset [1,5000] at 20/unit
    DBMS_OUTPUT.PUT_LINE('Case 4a: Fixed + Tier deadband (REVENUE_CALC_FROM)');
    v_tiers.DELETE;
    v_tiers(1).direction:='ARC'; v_tiers(1).tier_no:=1; v_tiers(1).tier_label:='T1';
    v_tiers(1).volume_from:=1; v_tiers(1).volume_to:=NULL; v_tiers(1).tier_unit_rate:=20;
    v_tiers(1).unit_rate_change_pct:=NULL; v_tiers(1).tier_amount:=NULL;
    -- Deadband ref: vol=107000, offset from v_up=105000 → 2000 × 20=40000, total=90000
    v_r := compute_fixed_tier_db(107000, 50000, 100000, 5, 5, v_tiers, 'N', 'Deadband');
    assert_eq('4a CALC_FROM=Deadband V=107000 (off=2000)', v_r.final_billing_amount, 90000);
    -- Baseline ref: vol=107000, offset from baseline=100000 → 7000 × 20=140000, total=190000
    v_r := compute_fixed_tier_db(107000, 50000, 100000, 5, 5, v_tiers, 'N', 'Baseline');
    assert_eq('4a CALC_FROM=Baseline V=107000 (off=7000)', v_r.final_billing_amount, 190000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('======================================================');
    IF v_fail = 0 THEN
      DBMS_OUTPUT.PUT_LINE('SELF-TEST PASSED: '|| v_pass ||'/'|| v_pass ||' scenarios');
    ELSE
      DBMS_OUTPUT.PUT_LINE('SELF-TEST FAILED: '|| v_fail ||' of '|| (v_pass+v_fail) ||' scenarios');
    END IF;
    DBMS_OUTPUT.PUT_LINE('======================================================');
  END self_test;

END pkg_oc_calc;
/
SHOW ERRORS

PROMPT >> core/05_pkg_calc.sql complete.
PROMPT >> Run:  SET SERVEROUTPUT ON;  EXEC pkg_oc_calc.self_test;
