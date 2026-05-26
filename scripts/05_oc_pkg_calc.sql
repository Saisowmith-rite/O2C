--==============================================================
-- 05_oc_pkg_calc.sql
-- OC Volume Billing -- Revenue Calculation Engine PKG_OC_CALC
--
-- Implements:
--   RULE-VB-C01  Flat Rate
--   RULE-VB-C02  Slab Incremental
--   RULE-VB-C03  Slab Bulk
--   RULE-VB-C04  Fixed Amount + Flat Deadband
--   RULE-VB-C05  Fixed Amount + Tier Based (4a1, Deadband-volume)
--   RULE-VB-C06  Fixed Amount + Tier Based (4a2, Baseline-volume)
--   RULE-VB-C07  MBG floor (universally applied)
--
-- Self-test covers all 20 worked scenarios.
--==============================================================
SET DEFINE OFF

CREATE OR REPLACE PACKAGE pkg_oc_calc AS

  /* ------------------- record types ------------------- */

  TYPE t_slab IS RECORD (
    slab_no     NUMBER,
    volume_from NUMBER,
    volume_to   NUMBER,          -- NULL = open upper
    slab_rate   NUMBER
  );
  TYPE t_slab_tab IS TABLE OF t_slab INDEX BY PLS_INTEGER;

  TYPE t_tier IS RECORD (
    direction             VARCHAR2(3),     -- 'ARC' | 'RRC'
    tier_no               NUMBER,
    tier_label            VARCHAR2(50),
    volume_from           NUMBER,
    volume_to             NUMBER,
    unit_rate_change_pct  NUMBER,
    tier_unit_rate        NUMBER,          -- Tier Based
    tier_amount           NUMBER           -- Tier Range Based
  );
  TYPE t_tier_tab IS TABLE OF t_tier INDEX BY PLS_INTEGER;

  TYPE t_result IS RECORD (
    calculated_revenue    NUMBER,
    final_billing_amount  NUMBER,
    mbg_override_flag     VARCHAR2(1),
    zone_label            VARCHAR2(80),
    breakdown             VARCHAR2(4000)
  );

  /* ------------------- scalar API ------------------- */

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

  /* ------------------- DB-driven API ------------------- */

  PROCEDURE compute_line (p_calc_line_id IN NUMBER);
  PROCEDURE compute_calc (p_calc_id      IN NUMBER);

  /* ------------------- self-test ------------------- */

  PROCEDURE self_test;

END pkg_oc_calc;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_oc_calc AS

  /* --------------- utility: MBG floor (C07) --------------- */
  PROCEDURE apply_mbg (
    p_calc_rev        IN  NUMBER,
    p_mbg_applicable  IN  VARCHAR2,
    p_mbg             IN  NUMBER,
    x_final           OUT NUMBER,
    x_override        OUT VARCHAR2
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

  /* --------------- C01 Flat --------------- */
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

  /* --------------- C02 Slab Incremental --------------- */
  FUNCTION compute_slab_incr (
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r           t_result;
    v_running   NUMBER := 0;
    v_units     NUMBER;
    v_slab_rev  NUMBER;
    v_eff_to    NUMBER;
    v_bd        VARCHAR2(4000);
    i           PLS_INTEGER;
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
                v_units ||' x '|| p_slabs(i).slab_rate ||
                ' = '|| v_slab_rev || CHR(10);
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

  /* --------------- C03 Slab Bulk --------------- */
  FUNCTION compute_slab_bulk (
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r t_result;
    v_rate NUMBER;
    i PLS_INTEGER;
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

  /* --------------- Fixed Amount, no deadband --------------- */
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

  /* --------------- C04 Fixed + Flat Deadband --------------- */
  FUNCTION compute_fixed_flat_db (
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_arc_rate NUMBER, p_rrc_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r      t_result;
    v_up   NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo   NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_adj  NUMBER := 0;
  BEGIN
    IF p_volume > v_up THEN
      v_adj := ROUND((p_volume - v_up) * NVL(p_arc_rate,0), 2);
      r.zone_label := 'ARC';
      r.breakdown  := 'Fixed '|| p_fixed ||' + ARC('|| (p_volume - v_up) ||
                      ' x '|| p_arc_rate ||')';
    ELSIF p_volume < v_lo THEN
      v_adj := -ROUND((v_lo - p_volume) * NVL(p_rrc_rate,0), 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Fixed '|| p_fixed ||' - RRC('|| (v_lo - p_volume) ||
                      ' x '|| p_rrc_rate ||')';
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := 'Within deadband ['||v_lo||', '||v_up||'] => fixed';
    END IF;
    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_fixed_flat_db;

  /* --------------- C05/C06 Fixed + Tier Based Deadband --------------- */
  FUNCTION compute_fixed_tier_db (
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_tiers t_tier_tab, p_range_based VARCHAR2 DEFAULT 'N',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r         t_result;
    v_up      NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo      NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_adj     NUMBER := 0;
    v_units   NUMBER;
    v_eff_fr  NUMBER;
    v_eff_to  NUMBER;
    v_tier_rev NUMBER;
    v_bd      VARCHAR2(4000);
    i         PLS_INTEGER;
    v_is_arc  BOOLEAN;
  BEGIN
    IF p_volume > v_up THEN
      v_is_arc := TRUE;
      r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN
      v_is_arc := FALSE;
      r.zone_label := 'RRC';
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
            IF p_range_based = 'Y' THEN
              v_tier_rev := ROUND(p_tiers(i).tier_amount, 2);
            ELSE
              v_tier_rev := ROUND(v_units * p_tiers(i).tier_unit_rate, 2);
            END IF;
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd || p_tiers(i).tier_label||': '|| v_units ||
                     ' x '|| NVL(p_tiers(i).tier_unit_rate, p_tiers(i).tier_amount)||
                     ' = +'|| v_tier_rev || CHR(10);
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND p_tiers(i).direction = 'RRC' THEN
        v_eff_fr := NVL(p_tiers(i).volume_from, p_volume);
        IF p_volume <= p_tiers(i).volume_to THEN
          v_units := p_tiers(i).volume_to - GREATEST(p_volume, v_eff_fr) + 1;
          IF v_units > 0 THEN
            IF p_range_based = 'Y' THEN
              v_tier_rev := ROUND(p_tiers(i).tier_amount, 2);
            ELSE
              v_tier_rev := ROUND(v_units * p_tiers(i).tier_unit_rate, 2);
            END IF;
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd || p_tiers(i).tier_label||': '|| v_units ||
                     ' x '|| NVL(p_tiers(i).tier_unit_rate, p_tiers(i).tier_amount)||
                     ' = -'|| v_tier_rev || CHR(10);
          END IF;
        END IF;
      END IF;
      i := p_tiers.NEXT(i);
    END LOOP;

    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg,
              r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Fixed '|| p_fixed || CHR(10) || v_bd ||
                   'Total = '|| r.calculated_revenue;
    RETURN r;
  END compute_fixed_tier_db;


  /* --------------- DB dispatch: one calc line --------------- */
  PROCEDURE compute_line (p_calc_line_id IN NUMBER) IS
    v_rc_line   oc_rate_card_line%ROWTYPE;
    v_cl        oc_revenue_calc_line%ROWTYPE;
    v_slabs     t_slab_tab;
    v_tiers     t_tier_tab;
    v_res       t_result;
    v_i         PLS_INTEGER := 0;
  BEGIN
    SELECT * INTO v_cl FROM oc_revenue_calc_line WHERE line_id = p_calc_line_id;
    SELECT * INTO v_rc_line FROM oc_rate_card_line WHERE line_id = v_cl.rate_card_line_id;

    -- derive boundaries for display
    IF v_rc_line.deadband_applicable = 'Yes' THEN
      UPDATE oc_revenue_calc_line
         SET upper_boundary = v_rc_line.baseline_volume * (1 + NVL(v_rc_line.upside_pct,0)/100),
             lower_boundary = v_rc_line.baseline_volume * (1 - NVL(v_rc_line.downside_pct,0)/100)
       WHERE line_id = p_calc_line_id;
    END IF;

    -- dispatch by rate type + deadband combination
    IF v_rc_line.rate_type = 'Flat' THEN
      v_res := compute_flat(
        v_cl.accrued_volume, v_rc_line.rate,
        v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Slab Incremental' THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rate_card_slab
                 WHERE line_id = v_rc_line.line_id
                 ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no     := s.slab_no;
        v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to   := s.volume_to;
        v_slabs(v_i).slab_rate   := s.slab_rate;
      END LOOP;
      v_res := compute_slab_incr(
        v_cl.accrued_volume, v_slabs,
        v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Slab Bulk' THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rate_card_slab
                 WHERE line_id = v_rc_line.line_id
                 ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no     := s.slab_no;
        v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to   := s.volume_to;
        v_slabs(v_i).slab_rate   := s.slab_rate;
      END LOOP;
      v_res := compute_slab_bulk(
        v_cl.accrued_volume, v_slabs,
        v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Fixed Amount' THEN
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        v_res := compute_fixed_no_db(
          v_cl.accrued_volume, v_rc_line.fixed_amount,
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        v_res := compute_fixed_flat_db(
          v_cl.accrued_volume, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSE   -- 'Tier Based' or 'Tier Range Based'
        FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                         unit_rate_change_pct, tier_unit_rate, tier_amount
                    FROM oc_rate_card_tier
                   WHERE line_id = v_rc_line.line_id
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

  /* --------------- recompute all lines of a calc --------------- */
  PROCEDURE compute_calc (p_calc_id IN NUMBER) IS
    v_total_calc  NUMBER := 0;
    v_total_final NUMBER := 0;
  BEGIN
    FOR l IN (SELECT line_id FROM oc_revenue_calc_line WHERE calc_id = p_calc_id) LOOP
      compute_line(l.line_id);
    END LOOP;
    SELECT NVL(SUM(calculated_revenue),0), NVL(SUM(final_billing_amount),0)
      INTO v_total_calc, v_total_final
      FROM oc_revenue_calc_line
     WHERE calc_id = p_calc_id;
    UPDATE oc_revenue_calc
       SET total_calc_revenue  = v_total_calc,
           total_final_billing = v_total_final,
           updated_on          = SYSTIMESTAMP
     WHERE calc_id = p_calc_id;
  END compute_calc;

  /* --------------- self-test: 20 sample scenarios --------------- */
  PROCEDURE self_test IS
    v_pass   PLS_INTEGER := 0;
    v_fail   PLS_INTEGER := 0;
    v_r      t_result;
    v_slabs  t_slab_tab;
    v_tiers  t_tier_tab;

    PROCEDURE assert_eq(p_name VARCHAR2, p_got NUMBER, p_exp NUMBER) IS
    BEGIN
      IF ROUND(p_got,2) = ROUND(p_exp,2) THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('  PASS  '|| RPAD(p_name,40) ||' = '|| p_got);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('  FAIL  '|| RPAD(p_name,40) ||' got '|| p_got ||
                             ' expected '|| p_exp);
      END IF;
    END;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('PKG_OC_CALC -- self-test');

    -- Case 1 Flat + MBG 12000 @rate 12
    v_r := compute_flat(500,  12, 'Yes', 12000); assert_eq('Flat.S1 V=500',  v_r.final_billing_amount, 12000);
    v_r := compute_flat(1500, 12, 'Yes', 12000); assert_eq('Flat.S2 V=1500', v_r.final_billing_amount, 18000);

    -- Case 2 Slab Incremental + MBG 12000 @ 70000 units
    v_slabs.DELETE;
    v_slabs(1).slab_no:=1; v_slabs(1).volume_from:=1;      v_slabs(1).volume_to:=10000; v_slabs(1).slab_rate:=10;
    v_slabs(2).slab_no:=2; v_slabs(2).volume_from:=10001;  v_slabs(2).volume_to:=50000; v_slabs(2).slab_rate:=9;
    v_slabs(3).slab_no:=3; v_slabs(3).volume_from:=50001;  v_slabs(3).volume_to:=NULL;  v_slabs(3).slab_rate:=8.5;
    v_r := compute_slab_incr(70000, v_slabs, 'Yes', 12000);
    assert_eq('SlabIncr V=70000', v_r.final_billing_amount, 630000);

    -- Case 3 Slab Bulk + MBG 12000 @ 70000 units
    v_r := compute_slab_bulk(70000, v_slabs, 'Yes', 12000);
    assert_eq('SlabBulk V=70000', v_r.final_billing_amount, 595000);

    -- Case 4a1 Fixed + Tier Based (Deadband-volume basis)
    v_tiers.DELETE;
    v_tiers(1).direction:='ARC'; v_tiers(1).tier_no:=1; v_tiers(1).tier_label:='ARC T1';
    v_tiers(1).volume_from:=4401; v_tiers(1).volume_to:=4800;
    v_tiers(1).unit_rate_change_pct:=10; v_tiers(1).tier_unit_rate:=45;
    v_tiers(2).direction:='ARC'; v_tiers(2).tier_no:=2; v_tiers(2).tier_label:='ARC T2';
    v_tiers(2).volume_from:=4801; v_tiers(2).volume_to:=5200;
    v_tiers(2).unit_rate_change_pct:=20; v_tiers(2).tier_unit_rate:=40;
    v_tiers(3).direction:='ARC'; v_tiers(3).tier_no:=3; v_tiers(3).tier_label:='ARC T3';
    v_tiers(3).volume_from:=5201; v_tiers(3).volume_to:=NULL;
    v_tiers(3).unit_rate_change_pct:=30; v_tiers(3).tier_unit_rate:=35;
    v_tiers(4).direction:='RRC'; v_tiers(4).tier_no:=1; v_tiers(4).tier_label:='RRC T1';
    v_tiers(4).volume_from:=3600; v_tiers(4).volume_to:=3799;
    v_tiers(4).unit_rate_change_pct:=5;  v_tiers(4).tier_unit_rate:=47.5;
    v_tiers(5).direction:='RRC'; v_tiers(5).tier_no:=2; v_tiers(5).tier_label:='RRC T2';
    v_tiers(5).volume_from:=3400; v_tiers(5).volume_to:=3599;
    v_tiers(5).unit_rate_change_pct:=10; v_tiers(5).tier_unit_rate:=45;
    v_tiers(6).direction:='RRC'; v_tiers(6).tier_no:=3; v_tiers(6).tier_label:='RRC T3';
    v_tiers(6).volume_from:=NULL; v_tiers(6).volume_to:=3399;
    v_tiers(6).unit_rate_change_pct:=15; v_tiers(6).tier_unit_rate:=42.5;

    v_r := compute_fixed_tier_db(4000, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a1 V=4000', v_r.final_billing_amount, 15000);
    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a1 V=4600', v_r.final_billing_amount, 24000);
    v_r := compute_fixed_tier_db(4900, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a1 V=4900', v_r.final_billing_amount, 37000);
    v_r := compute_fixed_tier_db(6000, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a1 V=6000', v_r.final_billing_amount, 77000);
    v_r := compute_fixed_tier_db(3900, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a1 V=3900', v_r.final_billing_amount, 15000);
    v_r := compute_fixed_tier_db(3700, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a1 V=3700 MBG', v_r.final_billing_amount, 12000);
    v_r := compute_fixed_tier_db(3500, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a1 V=3500 MBG', v_r.final_billing_amount, 12000);
    v_r := compute_fixed_tier_db(3000, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a1 V=3000 MBG', v_r.final_billing_amount, 12000);

    -- Case 4a2 Fixed + Tier Based (Baseline-volume basis)
    v_tiers.DELETE;
    v_tiers(1).direction:='ARC'; v_tiers(1).tier_no:=0; v_tiers(1).tier_label:='ARC T0';
    v_tiers(1).volume_from:=4001; v_tiers(1).volume_to:=4400;
    v_tiers(1).unit_rate_change_pct:=10; v_tiers(1).tier_unit_rate:=50;
    v_tiers(2).direction:='ARC'; v_tiers(2).tier_no:=1; v_tiers(2).tier_label:='ARC T1';
    v_tiers(2).volume_from:=4401; v_tiers(2).volume_to:=4800;
    v_tiers(2).unit_rate_change_pct:=10; v_tiers(2).tier_unit_rate:=45;
    v_tiers(3).direction:='ARC'; v_tiers(3).tier_no:=2; v_tiers(3).tier_label:='ARC T2';
    v_tiers(3).volume_from:=4801; v_tiers(3).volume_to:=5200;
    v_tiers(3).unit_rate_change_pct:=20; v_tiers(3).tier_unit_rate:=40;
    v_tiers(4).direction:='ARC'; v_tiers(4).tier_no:=3; v_tiers(4).tier_label:='ARC T3';
    v_tiers(4).volume_from:=5201; v_tiers(4).volume_to:=NULL;
    v_tiers(4).unit_rate_change_pct:=30; v_tiers(4).tier_unit_rate:=35;
    v_tiers(5).direction:='RRC'; v_tiers(5).tier_no:=0; v_tiers(5).tier_label:='RRC T0';
    v_tiers(5).volume_from:=3800; v_tiers(5).volume_to:=3999;
    v_tiers(5).unit_rate_change_pct:=5;  v_tiers(5).tier_unit_rate:=50;
    v_tiers(6).direction:='RRC'; v_tiers(6).tier_no:=1; v_tiers(6).tier_label:='RRC T1';
    v_tiers(6).volume_from:=3600; v_tiers(6).volume_to:=3799;
    v_tiers(6).unit_rate_change_pct:=5;  v_tiers(6).tier_unit_rate:=47.5;
    v_tiers(7).direction:='RRC'; v_tiers(7).tier_no:=2; v_tiers(7).tier_label:='RRC T2';
    v_tiers(7).volume_from:=3400; v_tiers(7).volume_to:=3599;
    v_tiers(7).unit_rate_change_pct:=10; v_tiers(7).tier_unit_rate:=45;
    v_tiers(8).direction:='RRC'; v_tiers(8).tier_no:=3; v_tiers(8).tier_label:='RRC T3';
    v_tiers(8).volume_from:=NULL; v_tiers(8).volume_to:=3399;
    v_tiers(8).unit_rate_change_pct:=15; v_tiers(8).tier_unit_rate:=42.5;

    v_r := compute_fixed_tier_db(4150, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a2 V=4150', v_r.final_billing_amount, 15000);
    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a2 V=4600', v_r.final_billing_amount, 44000);
    v_r := compute_fixed_tier_db(4900, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a2 V=4900', v_r.final_billing_amount, 57000);
    v_r := compute_fixed_tier_db(6000, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a2 V=6000', v_r.final_billing_amount, 97000);
    v_r := compute_fixed_tier_db(3900, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a2 V=3900', v_r.final_billing_amount, 15000);
    v_r := compute_fixed_tier_db(3700, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a2 V=3700 MBG', v_r.final_billing_amount, 12000);
    v_r := compute_fixed_tier_db(3500, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a2 V=3500 MBG', v_r.final_billing_amount, 12000);
    v_r := compute_fixed_tier_db(3000, 15000, 4000, 10, 5, v_tiers, 'N', 'Yes', 12000);
    assert_eq('4a2 V=3000 MBG', v_r.final_billing_amount, 12000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('======================================');
    IF v_fail = 0 THEN
      DBMS_OUTPUT.PUT_LINE('SELF-TEST PASSED: '|| v_pass ||'/'|| v_pass ||' scenarios');
    ELSE
      DBMS_OUTPUT.PUT_LINE('SELF-TEST FAILED: '|| v_fail ||' of '||
                           (v_pass+v_fail) ||' scenarios');
    END IF;
    DBMS_OUTPUT.PUT_LINE('======================================');
  END self_test;

END pkg_oc_calc;
/
SHOW ERRORS

PROMPT >> 05_oc_pkg_calc.sql complete.
PROMPT >> Run:  SET SERVEROUTPUT ON;  EXEC pkg_oc_calc.self_test;
