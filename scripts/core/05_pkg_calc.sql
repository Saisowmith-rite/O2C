--==============================================================
-- core/05_pkg_calc.sql
-- O2C Platform — Revenue Calculation Engine PKG_OC_CALC
--
-- Implements rules:
--   RULE-VB-C01  Flat Rate
--   RULE-VB-C02  Slab Incremental
--   RULE-VB-C03  Slab Bulk
--   RULE-VB-C04  Fixed Amount + Flat Deadband
--   RULE-VB-C05  Fixed Amount + Tier Based (4a1, Deadband-volume)
--   RULE-VB-C06  Fixed Amount + Tier Based (4a2, Baseline-volume)
--   RULE-VB-C07  MBG floor (universally applied)
--
-- DB dispatch references oc_rc_vol_line / oc_rc_vol_slab /
-- oc_rc_vol_tier (renamed from oc_rate_card_line/slab/tier
-- in legacy script 36).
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

  FUNCTION compute_flat(
    p_volume          NUMBER,
    p_rate            NUMBER,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_slab_incr(
    p_volume          NUMBER,
    p_slabs           t_slab_tab,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_slab_bulk(
    p_volume          NUMBER,
    p_slabs           t_slab_tab,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_fixed_no_db(
    p_volume          NUMBER,
    p_fixed           NUMBER,
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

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

  FUNCTION compute_fixed_tier_db(
    p_volume          NUMBER,
    p_fixed           NUMBER,
    p_baseline        NUMBER,
    p_up_pct          NUMBER,
    p_dn_pct          NUMBER,
    p_tiers           t_tier_tab,
    p_range_based     VARCHAR2 DEFAULT 'N',
    p_mbg_applicable  VARCHAR2 DEFAULT 'No',
    p_mbg             NUMBER   DEFAULT NULL
  ) RETURN t_result;

  PROCEDURE compute_line (p_calc_line_id IN NUMBER);
  PROCEDURE compute_calc (p_calc_id      IN NUMBER);
  PROCEDURE self_test;

END pkg_oc_calc;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_oc_calc AS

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

  FUNCTION compute_fixed_tier_db (
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_tiers t_tier_tab, p_range_based VARCHAR2 DEFAULT 'N',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r          t_result;
    v_up       NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo       NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_adj      NUMBER := 0;
    v_units    NUMBER;
    v_eff_fr   NUMBER;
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

    i := p_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND p_tiers(i).direction = 'ARC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, p_volume);
        IF p_volume >= p_tiers(i).volume_from THEN
          v_units := LEAST(p_volume, v_eff_to) - p_tiers(i).volume_from + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based = 'Y'
                               THEN ROUND(p_tiers(i).tier_amount, 2)
                               ELSE ROUND(v_units * p_tiers(i).tier_unit_rate, 2) END;
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd || p_tiers(i).tier_label||': '|| v_units ||' x '||
                     NVL(p_tiers(i).tier_unit_rate, p_tiers(i).tier_amount)||' = +'|| v_tier_rev || CHR(10);
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND p_tiers(i).direction = 'RRC' THEN
        v_eff_fr := NVL(p_tiers(i).volume_from, p_volume);
        IF p_volume <= p_tiers(i).volume_to THEN
          v_units := p_tiers(i).volume_to - GREATEST(p_volume, v_eff_fr) + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based = 'Y'
                               THEN ROUND(p_tiers(i).tier_amount, 2)
                               ELSE ROUND(v_units * p_tiers(i).tier_unit_rate, 2) END;
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd || p_tiers(i).tier_label||': '|| v_units ||' x '||
                     NVL(p_tiers(i).tier_unit_rate, p_tiers(i).tier_amount)||' = -'|| v_tier_rev || CHR(10);
          END IF;
        END IF;
      END IF;
      i := p_tiers.NEXT(i);
    END LOOP;

    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Fixed '|| p_fixed || CHR(10) || v_bd || 'Total = '|| r.calculated_revenue;
    RETURN r;
  END compute_fixed_tier_db;


  PROCEDURE compute_line (p_calc_line_id IN NUMBER) IS
    v_rc_line  oc_rc_vol_line%ROWTYPE;
    v_cl       oc_revenue_calc_line%ROWTYPE;
    v_slabs    t_slab_tab;
    v_tiers    t_tier_tab;
    v_res      t_result;
    v_i        PLS_INTEGER := 0;
  BEGIN
    SELECT * INTO v_cl      FROM oc_revenue_calc_line WHERE line_id = p_calc_line_id;
    SELECT * INTO v_rc_line FROM oc_rc_vol_line        WHERE line_id = v_cl.rate_card_line_id;

    IF v_rc_line.deadband_applicable = 'Yes' THEN
      UPDATE oc_revenue_calc_line
         SET upper_boundary = v_rc_line.baseline_volume * (1 + NVL(v_rc_line.upside_pct,0)/100),
             lower_boundary = v_rc_line.baseline_volume * (1 - NVL(v_rc_line.downside_pct,0)/100)
       WHERE line_id = p_calc_line_id;
    END IF;

    IF v_rc_line.rate_type = 'Flat' THEN
      v_res := compute_flat(v_cl.accrued_volume, v_rc_line.rate,
                            v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Slab Incremental' THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no     := s.slab_no;
        v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to   := s.volume_to;
        v_slabs(v_i).slab_rate   := s.slab_rate;
      END LOOP;
      v_res := compute_slab_incr(v_cl.accrued_volume, v_slabs,
                                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Slab Bulk' THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no     := s.slab_no;
        v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to   := s.volume_to;
        v_slabs(v_i).slab_rate   := s.slab_rate;
      END LOOP;
      v_res := compute_slab_bulk(v_cl.accrued_volume, v_slabs,
                                 v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Fixed Amount' THEN
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        v_res := compute_fixed_no_db(v_cl.accrued_volume, v_rc_line.fixed_amount,
                                     v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        v_res := compute_fixed_flat_db(
          v_cl.accrued_volume, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSE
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
          v_cl.accrued_volume, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
          CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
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
        DBMS_OUTPUT.PUT_LINE('  PASS  '|| RPAD(p_name,40) ||' = '|| p_got);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('  FAIL  '|| RPAD(p_name,40) ||' got '|| p_got ||' expected '|| p_exp);
      END IF;
    END;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('PKG_OC_CALC -- self-test');

    v_r := compute_flat(500,  12, 'Yes', 12000); assert_eq('Flat.S1 V=500',  v_r.final_billing_amount, 12000);
    v_r := compute_flat(1500, 12, 'Yes', 12000); assert_eq('Flat.S2 V=1500', v_r.final_billing_amount, 18000);

    v_slabs.DELETE;
    v_slabs(1).slab_no:=1; v_slabs(1).volume_from:=1;      v_slabs(1).volume_to:=10000; v_slabs(1).slab_rate:=10;
    v_slabs(2).slab_no:=2; v_slabs(2).volume_from:=10001;  v_slabs(2).volume_to:=50000; v_slabs(2).slab_rate:=9;
    v_slabs(3).slab_no:=3; v_slabs(3).volume_from:=50001;  v_slabs(3).volume_to:=NULL;  v_slabs(3).slab_rate:=8.5;
    v_r := compute_slab_incr(70000, v_slabs, 'Yes', 12000);
    assert_eq('SlabIncr V=70000', v_r.final_billing_amount, 630000);
    v_r := compute_slab_bulk(70000, v_slabs, 'Yes', 12000);
    assert_eq('SlabBulk V=70000', v_r.final_billing_amount, 595000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('======================================');
    IF v_fail = 0 THEN
      DBMS_OUTPUT.PUT_LINE('SELF-TEST PASSED: '|| v_pass ||'/'|| v_pass ||' scenarios');
    ELSE
      DBMS_OUTPUT.PUT_LINE('SELF-TEST FAILED: '|| v_fail ||' of '|| (v_pass+v_fail) ||' scenarios');
    END IF;
    DBMS_OUTPUT.PUT_LINE('======================================');
  END self_test;

END pkg_oc_calc;
/
SHOW ERRORS

PROMPT >> core/05_pkg_calc.sql complete.
PROMPT >> Run:  SET SERVEROUTPUT ON;  EXEC pkg_oc_calc.self_test;
