--==============================================================
-- migrations/15_fix_vol_billing.sql
-- O2C Platform — Two fixes in one pass
--
-- FIX 1: pkg_oc_calc.compute_flat_flat_db now honours
--   revenue_calc_from = 'Baseline Volume': base = baseline × rate
--   (previously always used entered_volume × rate)
--
-- FIX 2: POST /oc/ratecards/:id/update — Volume lines are now
--   MERGED in-place instead of DELETE+INSERT, so the FK
--   FK_OC_EVOL_RCL on OC_EST_VOL_LINE.RATE_CARD_LINE_ID no
--   longer fires when an estimation references the rate card.
--
-- Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT FIX 1 — Recompile pkg_oc_calc with Baseline Volume formula
PROMPT ============================================================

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
    p_volume NUMBER, p_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_slab_incr(
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_slab_bulk(
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_fixed_no_db(
    p_volume NUMBER, p_fixed NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_fixed_flat_db(
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_arc_rate NUMBER, p_rrc_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  FUNCTION compute_fixed_tier_db(
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_tiers t_tier_tab, p_range_based VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  -- Case 5b: p_revenue_calc_from = 'Baseline Volume' → base = baseline×rate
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

  FUNCTION compute_flat_tier_db(
    p_volume NUMBER, p_rate NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_tiers t_tier_tab, p_range_based VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result;

  PROCEDURE compute_line (p_calc_line_id IN NUMBER);
  PROCEDURE compute_calc (p_calc_id      IN NUMBER);
  PROCEDURE self_test;

END pkg_oc_calc;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY pkg_oc_calc AS

  PROCEDURE apply_mbg (
    p_calc_rev IN NUMBER, p_mbg_applicable IN VARCHAR2, p_mbg IN NUMBER,
    x_final OUT NUMBER, x_override OUT VARCHAR2
  ) IS
  BEGIN
    IF p_mbg_applicable = 'Yes' AND p_mbg IS NOT NULL AND p_calc_rev < p_mbg THEN
      x_final := p_mbg; x_override := 'Y';
    ELSE
      x_final := p_calc_rev; x_override := 'N';
    END IF;
  END apply_mbg;

  FUNCTION compute_flat(
    p_volume NUMBER, p_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS r t_result; BEGIN
    r.calculated_revenue := ROUND(p_volume * p_rate, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Flat';
    r.breakdown  := p_volume || ' x ' || p_rate || ' = ' || r.calculated_revenue;
    RETURN r;
  END compute_flat;

  FUNCTION compute_slab_incr(
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r t_result; v_running NUMBER := 0; v_units NUMBER; v_slab_rev NUMBER;
    v_eff_to NUMBER; v_bd VARCHAR2(4000); i PLS_INTEGER;
  BEGIN
    i := p_slabs.FIRST;
    WHILE i IS NOT NULL LOOP
      EXIT WHEN p_volume < p_slabs(i).volume_from;
      v_eff_to := NVL(p_slabs(i).volume_to, p_volume);
      v_units  := LEAST(p_volume, v_eff_to) - p_slabs(i).volume_from + 1;
      IF v_units > 0 THEN
        v_slab_rev := ROUND(v_units * p_slabs(i).slab_rate, 2);
        v_running  := v_running + v_slab_rev;
        v_bd := v_bd || 'Slab '||p_slabs(i).slab_no||': '||v_units||' x '||p_slabs(i).slab_rate||' = '||v_slab_rev||CHR(10);
      END IF;
      i := p_slabs.NEXT(i);
    END LOOP;
    r.calculated_revenue := v_running;
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Slab Incremental'; r.breakdown := v_bd || 'Total = ' || r.calculated_revenue;
    RETURN r;
  END compute_slab_incr;

  FUNCTION compute_slab_bulk(
    p_volume NUMBER, p_slabs t_slab_tab,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS r t_result; v_rate NUMBER; i PLS_INTEGER; BEGIN
    i := p_slabs.FIRST;
    WHILE i IS NOT NULL LOOP
      IF p_volume >= p_slabs(i).volume_from
         AND (p_slabs(i).volume_to IS NULL OR p_volume <= p_slabs(i).volume_to) THEN
        v_rate := p_slabs(i).slab_rate; EXIT;
      END IF;
      i := p_slabs.NEXT(i);
    END LOOP;
    r.calculated_revenue := ROUND(p_volume * v_rate, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Slab Bulk'; r.breakdown := p_volume || ' x ' || v_rate || ' = ' || r.calculated_revenue;
    RETURN r;
  END compute_slab_bulk;

  FUNCTION compute_fixed_no_db(
    p_volume NUMBER, p_fixed NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS r t_result; BEGIN
    r.calculated_revenue := ROUND(p_fixed, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.zone_label := 'Fixed'; r.breakdown := 'Fixed amount = ' || p_fixed;
    RETURN r;
  END compute_fixed_no_db;

  FUNCTION compute_fixed_flat_db(
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_arc_rate NUMBER, p_rrc_rate NUMBER,
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r t_result;
    v_up  NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo  NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_adj NUMBER := 0;
  BEGIN
    IF p_volume > v_up THEN
      v_adj := ROUND((p_volume - v_up) * NVL(p_arc_rate,0), 2);
      r.zone_label := 'ARC';
      r.breakdown  := 'Fixed '||p_fixed||' + ARC('||(p_volume-v_up)||' x '||p_arc_rate||')';
    ELSIF p_volume < v_lo THEN
      v_adj := -ROUND((v_lo - p_volume) * NVL(p_rrc_rate,0), 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Fixed '||p_fixed||' - RRC('||(v_lo-p_volume)||' x '||p_rrc_rate||')';
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := 'Within deadband ['||v_lo||', '||v_up||'] => fixed';
    END IF;
    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_fixed_flat_db;

  FUNCTION compute_fixed_tier_db(
    p_volume NUMBER, p_fixed NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_tiers t_tier_tab, p_range_based VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r t_result;
    v_up NUMBER := p_baseline*(1+NVL(p_up_pct,0)/100);
    v_lo NUMBER := p_baseline*(1-NVL(p_dn_pct,0)/100);
    v_ref_arc NUMBER; v_ref_rrc NUMBER; v_offset NUMBER;
    v_adj NUMBER := 0; v_units NUMBER; v_eff_to NUMBER;
    v_tier_rev NUMBER; v_bd VARCHAR2(4000); i PLS_INTEGER; v_is_arc BOOLEAN;
  BEGIN
    IF p_volume > v_up THEN v_is_arc := TRUE; r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN v_is_arc := FALSE; r.zone_label := 'RRC';
    ELSE
      r.zone_label := 'Within Band';
      r.calculated_revenue := ROUND(p_fixed, 2);
      apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
      r.breakdown := 'Within deadband ['||v_lo||', '||v_up||'] => fixed '||p_fixed;
      RETURN r;
    END IF;
    IF p_revenue_calc_from IN ('Baseline','Baseline Volume') THEN
      v_ref_arc := p_baseline; v_ref_rrc := p_baseline;
    ELSE
      v_ref_arc := v_up; v_ref_rrc := v_lo;
    END IF;
    v_offset := CASE WHEN v_is_arc THEN p_volume - v_ref_arc ELSE v_ref_rrc - p_volume END;
    i := p_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND p_tiers(i).direction = 'ARC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, v_offset);
        IF v_offset >= p_tiers(i).volume_from THEN
          v_units := LEAST(v_offset, v_eff_to) - p_tiers(i).volume_from + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based='Y' THEN ROUND(p_tiers(i).tier_amount,2)
                               ELSE ROUND(v_units*p_tiers(i).tier_unit_rate,2) END;
            v_adj := v_adj + v_tier_rev;
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND p_tiers(i).direction = 'RRC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, v_offset);
        IF v_offset >= p_tiers(i).volume_from THEN
          v_units := LEAST(v_offset, v_eff_to) - p_tiers(i).volume_from + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based='Y' THEN ROUND(p_tiers(i).tier_amount,2)
                               ELSE ROUND(v_units*p_tiers(i).tier_unit_rate,2) END;
            v_adj := v_adj - v_tier_rev;
          END IF;
        END IF;
      END IF;
      i := p_tiers.NEXT(i);
    END LOOP;
    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Fixed '||p_fixed||' (ref='||p_revenue_calc_from||', offset='||v_offset||')';
    RETURN r;
  END compute_fixed_tier_db;

  -- ---------------------------------------------------------------
  -- Case 5b — Flat Rate + Flat deadband
  -- p_revenue_calc_from = 'Baseline Volume': base = baseline × rate
  -- else: base = volume × rate
  -- ---------------------------------------------------------------
  FUNCTION compute_flat_flat_db(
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
      r.breakdown  := 'Base(baseline='||p_baseline||' x '||p_rate||')='||v_base||
                      ' + ARC('||(p_volume-v_up)||' x '||p_arc_rate||')='||v_adj;
    ELSIF p_volume < v_lo THEN
      v_adj := -ROUND((v_lo - p_volume) * NVL(p_rrc_rate,0), 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Base(baseline='||p_baseline||' x '||p_rate||')='||v_base||
                      ' - RRC('||(v_lo-p_volume)||' x '||p_rrc_rate||')='||ABS(v_adj);
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := 'Base='||v_base||' [within band '||v_lo||'-'||v_up||']';
    END IF;
    r.calculated_revenue := ROUND(v_base + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_flat_flat_db;

  FUNCTION compute_flat_tier_db(
    p_volume NUMBER, p_rate NUMBER, p_baseline NUMBER,
    p_up_pct NUMBER, p_dn_pct NUMBER,
    p_tiers t_tier_tab, p_range_based VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable VARCHAR2 DEFAULT 'No', p_mbg NUMBER DEFAULT NULL
  ) RETURN t_result IS
    r t_result;
    v_up NUMBER := p_baseline*(1+NVL(p_up_pct,0)/100);
    v_lo NUMBER := p_baseline*(1-NVL(p_dn_pct,0)/100);
    v_ref_arc NUMBER; v_ref_rrc NUMBER; v_offset NUMBER;
    v_adj NUMBER := 0; v_units NUMBER; v_eff_to NUMBER;
    v_tier_rev NUMBER; v_bd VARCHAR2(4000);
    v_base NUMBER := ROUND(p_volume * p_rate, 2);
    i PLS_INTEGER; v_is_arc BOOLEAN;
  BEGIN
    IF p_volume > v_up THEN v_is_arc := TRUE; r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN v_is_arc := FALSE; r.zone_label := 'RRC';
    ELSE
      r.zone_label := 'Within Band';
      r.calculated_revenue := v_base;
      apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
      r.breakdown := p_volume||' x '||p_rate||' = '||v_base||' [within band '||v_lo||'-'||v_up||']';
      RETURN r;
    END IF;
    IF p_revenue_calc_from IN ('Baseline','Baseline Volume') THEN
      v_ref_arc := p_baseline; v_ref_rrc := p_baseline;
    ELSE
      v_ref_arc := v_up; v_ref_rrc := v_lo;
    END IF;
    v_offset := CASE WHEN v_is_arc THEN p_volume - v_ref_arc ELSE v_ref_rrc - p_volume END;
    i := p_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND p_tiers(i).direction = 'ARC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, v_offset);
        IF v_offset >= p_tiers(i).volume_from THEN
          v_units := LEAST(v_offset, v_eff_to) - p_tiers(i).volume_from + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based='Y' THEN ROUND(p_tiers(i).tier_amount,2)
                               ELSE ROUND(v_units*p_tiers(i).tier_unit_rate,2) END;
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd||p_tiers(i).tier_label||': '||v_units||' x '||
                     NVL(p_tiers(i).tier_unit_rate,p_tiers(i).tier_amount)||' = +'||v_tier_rev||CHR(10);
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND p_tiers(i).direction = 'RRC' THEN
        v_eff_to := NVL(p_tiers(i).volume_to, v_offset);
        IF v_offset >= p_tiers(i).volume_from THEN
          v_units := LEAST(v_offset, v_eff_to) - p_tiers(i).volume_from + 1;
          IF v_units > 0 THEN
            v_tier_rev := CASE WHEN p_range_based='Y' THEN ROUND(p_tiers(i).tier_amount,2)
                               ELSE ROUND(v_units*p_tiers(i).tier_unit_rate,2) END;
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||p_tiers(i).tier_label||': '||v_units||' x '||
                     NVL(p_tiers(i).tier_unit_rate,p_tiers(i).tier_amount)||' = -'||v_tier_rev||CHR(10);
          END IF;
        END IF;
      END IF;
      i := p_tiers.NEXT(i);
    END LOOP;
    r.calculated_revenue := ROUND(v_base + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Base('||p_volume||' x '||p_rate||')='||v_base||
                   ' (ref='||p_revenue_calc_from||', offset='||v_offset||')'||CHR(10)||v_bd||'Total = '||r.calculated_revenue;
    RETURN r;
  END compute_flat_tier_db;


  PROCEDURE compute_line (p_calc_line_id IN NUMBER) IS
    v_rc_line  oc_rc_vol_line%ROWTYPE;
    v_cl       oc_revenue_calc_line%ROWTYPE;
    v_slabs    t_slab_tab;
    v_tiers    t_tier_tab;
    v_res      t_result;
    v_i        PLS_INTEGER := 0;
    v_eval_vol NUMBER;
  BEGIN
    SELECT * INTO v_cl      FROM oc_revenue_calc_line WHERE line_id = p_calc_line_id;
    SELECT * INTO v_rc_line FROM oc_rc_vol_line        WHERE line_id = v_cl.rate_card_line_id;

    v_eval_vol := v_cl.accrued_volume;

    IF v_rc_line.quarterly_adhoc = 'Yes' THEN
      DECLARE v_cy NUMBER; v_cm NUMBER; v_pid NUMBER; BEGIN
        SELECT period_year, period_month, project_id
          INTO v_cy, v_cm, v_pid
          FROM oc_revenue_calc WHERE calc_id = v_cl.calc_id;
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

    IF v_rc_line.deadband_applicable = 'Yes' THEN
      UPDATE oc_revenue_calc_line
         SET upper_boundary = v_rc_line.baseline_volume * (1 + NVL(v_rc_line.upside_pct,0)/100),
             lower_boundary = v_rc_line.baseline_volume * (1 - NVL(v_rc_line.downside_pct,0)/100)
       WHERE line_id = p_calc_line_id;
    END IF;

    IF v_rc_line.rate_type = 'Flat' THEN
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        v_res := compute_flat(v_eval_vol, v_rc_line.rate,
                              v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        v_res := compute_flat_flat_db(
          v_eval_vol, v_rc_line.rate, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          NVL(v_rc_line.revenue_calc_from, 'Entered Volume'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSE
        FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                         unit_rate_change_pct, tier_unit_rate, tier_amount
                    FROM oc_rc_vol_tier WHERE line_id = v_rc_line.line_id
                   ORDER BY direction, tier_no) LOOP
          v_i := v_i + 1;
          v_tiers(v_i).direction := t.direction; v_tiers(v_i).tier_no := t.tier_no;
          v_tiers(v_i).tier_label := t.tier_label; v_tiers(v_i).volume_from := t.volume_from;
          v_tiers(v_i).volume_to := t.volume_to; v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
          v_tiers(v_i).tier_unit_rate := t.tier_unit_rate; v_tiers(v_i).tier_amount := t.tier_amount;
        END LOOP;
        v_res := compute_flat_tier_db(
          v_eval_vol, v_rc_line.rate, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
          CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      END IF;

    ELSIF v_rc_line.rate_type = 'Slab Incremental' THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no := s.slab_no; v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to := s.volume_to; v_slabs(v_i).slab_rate := s.slab_rate;
      END LOOP;
      v_res := compute_slab_incr(v_eval_vol, v_slabs, v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Slab Bulk' THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no := s.slab_no; v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to := s.volume_to; v_slabs(v_i).slab_rate := s.slab_rate;
      END LOOP;
      v_res := compute_slab_bulk(v_eval_vol, v_slabs, v_rc_line.mbg_applicable, v_rc_line.mbg_amount);

    ELSIF v_rc_line.rate_type = 'Fixed Amount' THEN
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        v_res := compute_fixed_no_db(v_eval_vol, v_rc_line.fixed_amount,
                                     v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        v_res := compute_fixed_flat_db(
          v_eval_vol, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSE
        FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                         unit_rate_change_pct, tier_unit_rate, tier_amount
                    FROM oc_rc_vol_tier WHERE line_id = v_rc_line.line_id
                   ORDER BY direction, tier_no) LOOP
          v_i := v_i + 1;
          v_tiers(v_i).direction := t.direction; v_tiers(v_i).tier_no := t.tier_no;
          v_tiers(v_i).tier_label := t.tier_label; v_tiers(v_i).volume_from := t.volume_from;
          v_tiers(v_i).volume_to := t.volume_to; v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
          v_tiers(v_i).tier_unit_rate := t.tier_unit_rate; v_tiers(v_i).tier_amount := t.tier_amount;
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
    v_total_calc NUMBER := 0; v_total_final NUMBER := 0;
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
    v_pass PLS_INTEGER := 0; v_fail PLS_INTEGER := 0;
    v_r t_result; v_slabs t_slab_tab; v_tiers t_tier_tab;
    PROCEDURE assert_eq(p_name VARCHAR2, p_got NUMBER, p_exp NUMBER) IS
    BEGIN
      IF ROUND(p_got,2) = ROUND(p_exp,2) THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('  PASS  '|| RPAD(p_name,55) ||' = '|| p_got);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('  FAIL  '|| RPAD(p_name,55) ||' got '|| p_got ||' expected '|| p_exp);
      END IF;
    END;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('PKG_OC_CALC -- self-test');
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');

    -- Case 1
    v_r := compute_flat(500,  12, 'Yes', 12000);
    assert_eq('Flat V=500  MBG=12000 (MBG kicks in)',        v_r.final_billing_amount, 12000);
    v_r := compute_flat(1500, 12, 'Yes', 12000);
    assert_eq('Flat V=1500 MBG=12000 (above MBG)',           v_r.final_billing_amount, 18000);

    -- Case 5b: Flat + Flat deadband, Entered Volume (default)
    -- baseline=10000, up=10%, dn=10% → vup=11000, vlo=9000
    v_r := compute_flat_flat_db(10500, 5, 10000, 10, 10, 2, 1);
    assert_eq('5b Within band V=10500 (entered-vol base)',    v_r.final_billing_amount, 52500);
    v_r := compute_flat_flat_db(12000, 5, 10000, 10, 10, 2, 1);
    assert_eq('5b ARC V=12000 excess=1000 (entered-vol)',     v_r.final_billing_amount, 62000);
    v_r := compute_flat_flat_db(8000,  5, 10000, 10, 10, 2, 1);
    assert_eq('5b RRC V=8000  shortfall=1000 (entered-vol)', v_r.final_billing_amount, 39000);

    -- Case 5b: Flat + Flat deadband, Baseline Volume
    -- base = 10000×5=50000; ARC (12000-11000)×2=2000 → 52000
    v_r := compute_flat_flat_db(12000, 5, 10000, 10, 10, 2, 1, 'Baseline Volume');
    assert_eq('5b ARC V=12000 excess=1000 (baseline base)',   v_r.final_billing_amount, 52000);
    -- base = 10000×5=50000; RRC (9000-8000)×1=1000 → 49000
    v_r := compute_flat_flat_db(8000,  5, 10000, 10, 10, 2, 1, 'Baseline Volume');
    assert_eq('5b RRC V=8000  shortfall=1000 (baseline base)',v_r.final_billing_amount, 49000);
    -- within band → base = 10000×5=50000 (no adj)
    v_r := compute_flat_flat_db(10500, 5, 10000, 10, 10, 2, 1, 'Baseline Volume');
    assert_eq('5b Within band V=10500 (baseline base)',        v_r.final_billing_amount, 50000);
    -- MBG: V=500, base=10000×5=50000; RRC=(9000-500)×1=8500; final=41500 > MBG=5000 → no override
    v_r := compute_flat_flat_db(500, 5, 10000, 10, 10, 2, 1, 'Baseline Volume', 'Yes', 5000);
    assert_eq('5b RRC + MBG V=500 baseline base (no override)',v_r.final_billing_amount, 41500);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('======================================================');
    IF v_fail = 0 THEN
      DBMS_OUTPUT.PUT_LINE('SELF-TEST PASSED: '|| v_pass ||'/'|| v_pass ||' scenarios');
    ELSE
      DBMS_OUTPUT.PUT_LINE('SELF-TEST FAILED: '|| v_fail ||' of '||(v_pass+v_fail)||' scenarios');
    END IF;
    DBMS_OUTPUT.PUT_LINE('======================================================');
  END self_test;

END pkg_oc_calc;
/
SHOW ERRORS

PROMPT ============================================================
PROMPT FIX 2 — Redefine POST :id/update to MERGE vol lines in-place
PROMPT         (avoids FK_OC_EVOL_RCL violation on OC_EST_VOL_LINE)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/update',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body        CLOB          := :body_text;
  l_user        VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_rc_id       NUMBER        := :id;
  l_prev_status VARCHAR2(20);
  l_new_status  VARCHAR2(20);
  l_prev_ver    NUMBER;
  l_new_ver     NUMBER;
  l_model       VARCHAR2(30);
  l_new_model   VARCHAR2(30);
  l_line_id     NUMBER;
  l_reset       VARCHAR2(1) := 'N';
  l_bump        VARCHAR2(1) := 'N';
  l_snapshot    CLOB;
  l_lines_json  CLOB;
  l_bph         NUMBER;
  l_hours       NUMBER;
  l_processed_labor_lines SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST();
BEGIN
  SELECT status, NVL(version_no,1), NVL(revenue_model,'Volume')
    INTO l_prev_status, l_prev_ver, l_model
    FROM oc_rate_card WHERE rate_card_id = l_rc_id FOR UPDATE;

  IF l_prev_status = 'Cancelled' THEN
    :status_code := 403;
    HTP.P('{"error":"Rate card in status Cancelled cannot be edited."}');
    RETURN;
  END IF;

  IF l_prev_status IN ('PendingL1','PendingL2','Rejected','Approved') THEN
    l_new_status := 'PendingL1'; l_reset := 'Y';
  ELSE
    l_new_status := l_prev_status;
  END IF;

  IF l_prev_status = 'Approved' THEN
    l_bump := 'Y'; l_new_ver := l_prev_ver + 1;
  ELSE
    l_new_ver := l_prev_ver;
  END IF;

  IF l_bump = 'Y' THEN
    l_lines_json := TO_CLOB('[]');
    IF l_model = 'Volume' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE vl.line_no,'itemId' VALUE vl.item_id,
                 'unitId' VALUE vl.unit_id,'rateType' VALUE vl.rate_type,'rate' VALUE vl.rate,
                 'fixedAmount' VALUE vl.fixed_amount,'mbgApplicable' VALUE vl.mbg_applicable,
                 'mbgAmount' VALUE vl.mbg_amount,'deadbandApplicable' VALUE vl.deadband_applicable,
                 'deadbandType' VALUE vl.deadband_type,'baselineVolume' VALUE vl.baseline_volume,
                 'upsidePct' VALUE vl.upside_pct,'downsidePct' VALUE vl.downside_pct,
                 'arcUnitRate' VALUE vl.arc_unit_rate,'rrcUnitRate' VALUE vl.rrc_unit_rate,
                 'revenueCalcFrom' VALUE vl.revenue_calc_from,'quarterlyAdhoc' VALUE vl.quarterly_adhoc,
                 'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,  'YYYY-MM-DD')
                 RETURNING CLOB) ORDER BY vl.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_vol_line vl WHERE vl.rate_card_id = l_rc_id;
    ELSIF l_model = 'Labor / T&M' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE ll.line_no,'roleCatalogueId' VALUE ll.role_catalogue_id,
                 'roleName' VALUE ll.role_name,'bandGrade' VALUE ll.band_grade,
                 'country' VALUE ll.country,'uom' VALUE ll.uom,
                 'uomBillRate' VALUE ll.uom_bill_rate,'billRatePerHour' VALUE ll.bill_rate_per_hour,
                 'effectiveStartDate' VALUE TO_CHAR(ll.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(ll.effective_end_date,  'YYYY-MM-DD')
                 RETURNING CLOB) ORDER BY ll.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_labor_line ll WHERE ll.rate_card_id = l_rc_id;
    END IF;
    IF l_lines_json IS NULL THEN l_lines_json := TO_CLOB('[]'); END IF;

    SELECT JSON_OBJECT(
             'rateCardId' VALUE rc.rate_card_id,'rateCardNumber' VALUE rc.rate_card_number,
             'versionNo' VALUE rc.version_no,'status' VALUE rc.status,
             'revenueModel' VALUE rc.revenue_model,'clientId' VALUE rc.client_id,
             'opportunityName' VALUE rc.opportunity_name,'currencyCode' VALUE rc.currency_code,
             'lines' VALUE l_lines_json FORMAT JSON RETURNING CLOB)
    INTO l_snapshot FROM oc_rate_card rc WHERE rc.rate_card_id = l_rc_id;

    INSERT INTO oc_rate_card_history (rate_card_id, version_no, snapshot_json, created_by)
    VALUES (l_rc_id, l_prev_ver, l_snapshot, l_user);
  END IF;

  UPDATE oc_rate_card
     SET client_id            = TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
         opportunity_name     = JSON_VALUE(l_body,'$.opportunityName'),
         opportunity_id       = JSON_VALUE(l_body,'$.opportunityId'),
         currency_code        = JSON_VALUE(l_body,'$.currencyCode'),
         contract_number      = JSON_VALUE(l_body,'$.contractNumber'),
         revenue_model        = NVL(JSON_VALUE(l_body,'$.revenueModel'), revenue_model),
         uom                  = JSON_VALUE(l_body,'$.uom'),
         estimated_revenue    = TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
         effective_start_date = CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
         effective_end_date   = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),1,10),'YYYY-MM-DD') END,
         contract_start_date  = CASE WHEN JSON_VALUE(l_body,'$.contractStartDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractStartDate'),1,10),'YYYY-MM-DD') END,
         contract_end_date    = CASE WHEN JSON_VALUE(l_body,'$.contractEndDate') IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractEndDate'),1,10),'YYYY-MM-DD') END,
         status               = l_new_status,
         version_no           = l_new_ver,
         updated_by           = l_user,
         updated_on           = SYSTIMESTAMP,
         submitted_by         = CASE WHEN l_reset='Y' THEN l_user ELSE submitted_by END,
         submitted_on         = CASE WHEN l_reset='Y' THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by       = CASE WHEN l_reset='Y' THEN NULL ELSE l1_approved_by END,
         l1_approved_on       = CASE WHEN l_reset='Y' THEN NULL ELSE l1_approved_on END,
         l2_approved_by       = CASE WHEN l_reset='Y' THEN NULL ELSE l2_approved_by END,
         l2_approved_on       = CASE WHEN l_reset='Y' THEN NULL ELSE l2_approved_on END,
         rejection_reason     = CASE WHEN l_reset='Y' THEN NULL ELSE rejection_reason END
   WHERE rate_card_id = l_rc_id;

  l_new_model := NVL(JSON_VALUE(l_body,'$.revenueModel'), l_model);

  IF l_new_model = 'Volume' THEN
    -- MERGE approach: update existing line_no in-place (preserves line_id FK),
    -- insert new line_nos, delete removed line_nos only when not referenced.
    -- Slabs/tiers are always replaced (no FK from estimation to these tables).
    DELETE FROM oc_rc_vol_slab WHERE line_id IN (SELECT line_id FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id);
    DELETE FROM oc_rc_vol_tier  WHERE line_id IN (SELECT line_id FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id);

    DELETE FROM oc_rc_vol_line
     WHERE rate_card_id = l_rc_id
       AND line_no NOT IN (
         SELECT j.line_no FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (line_no NUMBER PATH '$.lineNo')) j)
       AND line_id NOT IN (SELECT DISTINCT rate_card_line_id FROM oc_est_vol_line);

    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no             NUMBER       PATH '$.lineNo',
        item_id             NUMBER       PATH '$.itemId',
        unit_id             NUMBER       PATH '$.unitId',
        rate_type           VARCHAR2(30) PATH '$.rateType',
        rate                NUMBER       PATH '$.rate',
        fixed_amount        NUMBER       PATH '$.fixedAmount',
        mbg_applicable      VARCHAR2(3)  PATH '$.mbgApplicable',
        mbg_amount          NUMBER       PATH '$.mbgAmount',
        deadband_applicable VARCHAR2(3)  PATH '$.deadbandApplicable',
        deadband_type       VARCHAR2(30) PATH '$.deadbandType',
        baseline_volume     NUMBER       PATH '$.baselineVolume',
        upside_pct          NUMBER       PATH '$.upsidePct',
        downside_pct        NUMBER       PATH '$.downsidePct',
        arc_unit_rate       NUMBER       PATH '$.arcUnitRate',
        rrc_unit_rate       NUMBER       PATH '$.rrcUnitRate',
        revenue_calc_from   VARCHAR2(30) PATH '$.revenueCalcFrom',
        quarterly_adhoc     VARCHAR2(3)  PATH '$.quarterlyAdhoc',
        eff_start_str       VARCHAR2(50) PATH '$.effectiveStartDate',
        eff_end_str         VARCHAR2(50) PATH '$.effectiveEndDate',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers'))
    ) LOOP
      BEGIN
        SELECT line_id INTO l_line_id FROM oc_rc_vol_line
         WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;
        UPDATE oc_rc_vol_line
           SET item_id             = ln.item_id,
               unit_id             = ln.unit_id,
               rate_type           = ln.rate_type,
               rate                = ln.rate,
               fixed_amount        = ln.fixed_amount,
               mbg_applicable      = NVL(ln.mbg_applicable,'No'),
               mbg_amount          = ln.mbg_amount,
               deadband_applicable = NVL(ln.deadband_applicable,'No'),
               deadband_type       = ln.deadband_type,
               baseline_volume     = ln.baseline_volume,
               upside_pct          = ln.upside_pct,
               downside_pct        = ln.downside_pct,
               arc_unit_rate       = ln.arc_unit_rate,
               rrc_unit_rate       = ln.rrc_unit_rate,
               revenue_calc_from   = ln.revenue_calc_from,
               quarterly_adhoc     = NVL(ln.quarterly_adhoc,'No'),
               effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL
                                          ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
               effective_end_date   = CASE WHEN ln.eff_end_str IS NULL THEN NULL
                                          ELSE TO_DATE(SUBSTR(ln.eff_end_str,1,10),'YYYY-MM-DD') END,
               updated_by = l_user,
               updated_on = SYSTIMESTAMP
         WHERE line_id = l_line_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        INSERT INTO oc_rc_vol_line (
          rate_card_id, line_no, item_id, unit_id,
          rate_type, rate, fixed_amount, mbg_applicable, mbg_amount,
          deadband_applicable, deadband_type, baseline_volume, upside_pct, downside_pct,
          arc_unit_rate, rrc_unit_rate, revenue_calc_from, quarterly_adhoc,
          effective_start_date, effective_end_date, created_by, created_on)
        VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
                ln.rate_type, ln.rate, ln.fixed_amount,
                NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
                NVL(ln.deadband_applicable,'No'), ln.deadband_type,
                ln.baseline_volume, ln.upside_pct, ln.downside_pct,
                ln.arc_unit_rate, ln.rrc_unit_rate, ln.revenue_calc_from,
                NVL(ln.quarterly_adhoc,'No'),
                CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
                CASE WHEN ln.eff_end_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,1,10),'YYYY-MM-DD') END,
                l_user, SYSTIMESTAMP)
        RETURNING line_id INTO l_line_id;
      END;

      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json,'$[*]' COLUMNS (
               slab_no NUMBER PATH '$.slabNo', volume_from NUMBER PATH '$.volumeFrom',
               volume_to NUMBER PATH '$.volumeTo', slab_rate NUMBER PATH '$.slabRate')) s;
      END IF;

      IF ln.tiers_json IS NOT NULL AND ln.tiers_json != '[]' THEN
        INSERT INTO oc_rc_vol_tier (
          line_id, direction, tier_no, tier_label,
          unit_rate_change_pct, tier_unit_rate, tier_amount,
          volume_from, volume_to, created_by, created_on)
        SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
               t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
               t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.tiers_json,'$[*]' COLUMNS (
               direction VARCHAR2(3) PATH '$.direction', tier_no NUMBER PATH '$.tierNo',
               tier_label VARCHAR2(30) PATH '$.tierLabel',
               unit_rate_change_pct NUMBER PATH '$.unitRateChangePct',
               tier_unit_rate NUMBER PATH '$.tierUnitRate', tier_amount NUMBER PATH '$.tierAmount',
               volume_from NUMBER PATH '$.volumeFrom', volume_to NUMBER PATH '$.volumeTo')) t;
      END IF;
    END LOOP;

  ELSE
    -- Milestone lines have no estimation FK: safe to DELETE+INSERT.
    -- Labor lines DO have an FK (FK_OC_ERLS_LABOR_LINE, oc_est_rls_line) and
    -- are handled via UPSERT in the 'Labor / T&M' branch below — never
    -- blanket-deleted here (would raise ORA-02292 whenever an estimation
    -- still references the line).
    DELETE FROM oc_rc_milestone  WHERE rate_card_id = l_rc_id;

    IF l_new_model = 'Labor / T&M' THEN
      FOR ln IN (
        SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
          line_no           NUMBER        PATH '$.lineNo',
          role_catalogue_id NUMBER        PATH '$.roleCatalogueId',
          role_name         VARCHAR2(200) PATH '$.roleName',
          band_grade        VARCHAR2(100) PATH '$.bandGrade',
          country           VARCHAR2(50)  PATH '$.country',
          uom               VARCHAR2(30)  PATH '$.uom',
          uom_bill_rate     NUMBER        PATH '$.uomBillRate',
          eff_start_str     VARCHAR2(50)  PATH '$.effectiveStartDate',
          eff_end_str       VARCHAR2(50)  PATH '$.effectiveEndDate'))
      ) LOOP
        l_bph := NULL; l_hours := NULL;
        IF ln.uom_bill_rate IS NOT NULL THEN
          IF    LOWER(ln.uom) = 'hourly' THEN l_bph := ROUND(ln.uom_bill_rate, 2);
          ELSIF LOWER(ln.uom) = 'daily'  THEN l_bph := ROUND(ln.uom_bill_rate / 8, 2);
          ELSIF LOWER(ln.uom) = 'weekly' THEN l_bph := ROUND(ln.uom_bill_rate / 40, 2);
          ELSE
            BEGIN SELECT billable_hours INTO l_hours FROM oc_rc_uom_billable
                   WHERE rate_card_id = l_rc_id AND LOWER(country) = LOWER(ln.country) AND ROWNUM = 1;
            EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
            IF l_hours IS NULL THEN
              BEGIN SELECT billable_hours INTO l_hours FROM oc_billable_hours
                     WHERE LOWER(country) = LOWER(ln.country) AND LOWER(uom) = LOWER(ln.uom)
                       AND status = 'Active'
                       AND effective_from = (SELECT MAX(effective_from) FROM oc_billable_hours
                                              WHERE LOWER(country) = LOWER(ln.country)
                                                AND LOWER(uom) = LOWER(ln.uom) AND status = 'Active');
              EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
            END IF;
            IF l_hours IS NOT NULL AND l_hours > 0 THEN l_bph := ROUND(ln.uom_bill_rate / l_hours, 2); END IF;
          END IF;
        END IF;

        -- UPSERT: update existing line (preserves line_id so FK_OC_ERLS_LABOR_LINE
        -- from estimations stays valid); insert only when line_no is new on this RC.
        UPDATE oc_rc_labor_line
           SET role_catalogue_id    = ln.role_catalogue_id,
               role_name            = ln.role_name,
               band_grade           = ln.band_grade,
               country              = ln.country,
               uom                  = ln.uom,
               uom_bill_rate        = ln.uom_bill_rate,
               bill_rate_per_hour   = l_bph,
               effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL
                                           ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
               effective_end_date   = CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                                           ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
               updated_by           = l_user,
               updated_on           = SYSTIMESTAMP
         WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;

        IF SQL%ROWCOUNT = 0 THEN
          INSERT INTO oc_rc_labor_line (
            rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
            country, uom, uom_bill_rate, bill_rate_per_hour,
            effective_start_date, effective_end_date, created_by, created_on)
          VALUES (l_rc_id, ln.line_no, ln.role_catalogue_id, ln.role_name, ln.band_grade,
                  ln.country, ln.uom, ln.uom_bill_rate, l_bph,
                  CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
                  CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
                  l_user, SYSTIMESTAMP);
        END IF;

        l_processed_labor_lines.EXTEND;
        l_processed_labor_lines(l_processed_labor_lines.LAST) := ln.line_no;
      END LOOP;

      -- Drop labor lines removed from the payload only when they are not
      -- referenced by any estimation's Resource Loading (FK_OC_ERLS_LABOR_LINE).
      DELETE FROM oc_rc_labor_line ll
       WHERE ll.rate_card_id = l_rc_id
         AND ll.line_no NOT IN (SELECT COLUMN_VALUE FROM TABLE(l_processed_labor_lines))
         AND NOT EXISTS (SELECT 1 FROM oc_est_rls_line rls WHERE rls.rc_labor_line_id = ll.line_id);

    ELSIF l_new_model IN ('Capacity','Milestone') THEN
      FOR ln IN (
        SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
          line_no          NUMBER         PATH '$.lineNo',
          milestone_name   VARCHAR2(500)  PATH '$.milestoneName',
          target_date_str  VARCHAR2(50)   PATH '$.targetDate',
          fixed_amount     NUMBER         PATH '$.fixedAmount',
          sign_off_def     VARCHAR2(2000) PATH '$.signOffDefinition',
          impact           VARCHAR2(2000) PATH '$.impact',
          percent_of_total NUMBER         PATH '$.percentOfTotal',
          accrual_status   VARCHAR2(50)   PATH '$.accrualStatus'))
      ) LOOP
        INSERT INTO oc_rc_milestone (
          rate_card_id, line_no, milestone_name, target_date,
          fixed_amount, sign_off_definition, impact,
          percent_of_total, accrual_status, created_by, created_on)
        VALUES (l_rc_id, ln.line_no, ln.milestone_name,
                CASE WHEN ln.target_date_str IS NULL THEN NULL
                     ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
                ln.fixed_amount, ln.sign_off_def, ln.impact,
                ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
      END LOOP;
    END IF;
  END IF;

  IF l_reset = 'Y' THEN
    INSERT INTO oc_rate_card_approval (
      rate_card_id, action, prev_status, new_status, performed_by, comments)
    VALUES (l_rc_id, 'Edit', l_prev_status, l_new_status, l_user,
            CASE WHEN l_bump='Y'
              THEN 'Edited by '||l_user||'. v'||l_prev_ver||' preserved in history. Approval reset.'
              ELSE 'Edited by '||l_user||' in '||l_prev_status||'. Approval reset to PendingL1.'
            END);
  END IF;

  COMMIT;
  :status_code := 200;
  HTP.P('{"rateCardId":'||l_rc_id||
        ',"prevStatus":"'||l_prev_status||
        '","status":"'||l_new_status||
        '","resetApproval":'||CASE WHEN l_reset='Y' THEN 'true' ELSE 'false' END||'}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"'||REPLACE(SQLERRM,'"','\"')||'"}');
END;
    ~'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/update handler redefined (MERGE vol lines). OK.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('FAILED: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT  15_fix_vol_billing.sql complete.
PROMPT  FIX 1: pkg_oc_calc recompiled — Baseline Volume formula active.
PROMPT  FIX 2: POST :id/update MERGE — FK_OC_EVOL_RCL no longer fires.
PROMPT  Run self-test: SET SERVEROUTPUT ON; EXEC pkg_oc_calc.self_test;
PROMPT ============================================================
