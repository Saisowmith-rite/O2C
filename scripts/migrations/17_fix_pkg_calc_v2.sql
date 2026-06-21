--==============================================================
-- migrations/17_fix_pkg_calc_v2.sql
-- Fix 3 bugs in pkg_oc_calc introduced in migration 15
--
-- BUG 1: compute_fixed_flat_db — no p_revenue_calc_from param,
--        always adjusts from vUp/vLo even when BLVol selected.
--        Fix: add param; ARC adj = (vol-baseline)×rate for BLVol.
--
-- BUG 2: compute_fixed_tier_db — offset-based tier matching
--        (offset=200 vs tier.from=4401) always fails with
--        absolute volume tier data stored in DB.
--        Fix: absolute matching — tier.from >= v_ref AND vol >= tier.from.
--
-- BUG 3: compute_flat_tier_db — base uses vol×rate even for BLVol
--        (should be baseline×rate); same offset bug as #2.
--        Fix: BLVol base = baseline×rate; same absolute tier matching.
--
-- Run as the ORDS-enabled schema in SQL Developer.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT 17 — Recompile pkg_oc_calc: fix BLVol adj + absolute tier matching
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

  -- BUG 1 FIX: added p_revenue_calc_from
  FUNCTION compute_fixed_flat_db(
    p_volume            NUMBER,
    p_fixed             NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_arc_rate          NUMBER,
    p_rrc_rate          NUMBER,
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result;

  -- BUG 2 FIX: absolute volume tier matching
  FUNCTION compute_fixed_tier_db(
    p_volume            NUMBER,
    p_fixed             NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_tiers             t_tier_tab,
    p_range_based       VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result;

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

  -- BUG 3 FIX: BLVol base + absolute tier matching
  FUNCTION compute_flat_tier_db(
    p_volume            NUMBER,
    p_rate              NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_tiers             t_tier_tab,
    p_range_based       VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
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

  -- ---------------------------------------------------------------
  -- BUG 1 FIX: p_revenue_calc_from now controls adjustment reference
  --   DBVol: ARC adj from vUp,      RRC adj from vLo
  --   BLVol: ARC adj from baseline, RRC adj from baseline
  -- ---------------------------------------------------------------
  FUNCTION compute_fixed_flat_db(
    p_volume            NUMBER,
    p_fixed             NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_arc_rate          NUMBER,
    p_rrc_rate          NUMBER,
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result IS
    r         t_result;
    v_up      NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo      NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    v_ref_arc NUMBER;
    v_ref_rrc NUMBER;
    v_adj     NUMBER := 0;
  BEGIN
    v_ref_arc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_up END;
    v_ref_rrc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_lo END;
    IF p_volume > v_up THEN
      v_adj        := ROUND((p_volume - v_ref_arc) * NVL(p_arc_rate,0), 2);
      r.zone_label := 'ARC';
      r.breakdown  := 'Fixed '||p_fixed||' + ARC('||(p_volume-v_ref_arc)||' x '||p_arc_rate||')='||v_adj;
    ELSIF p_volume < v_lo THEN
      v_adj        := -ROUND((v_ref_rrc - p_volume) * NVL(p_rrc_rate,0), 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Fixed '||p_fixed||' - RRC('||(v_ref_rrc-p_volume)||' x '||p_rrc_rate||')='||ABS(v_adj);
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := 'Within deadband ['||v_lo||', '||v_up||'] => fixed';
    END IF;
    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_fixed_flat_db;

  -- ---------------------------------------------------------------
  -- BUG 2 FIX: absolute volume tier matching (removed offset logic)
  --   ARC Tier Based:   include if tier.from >= v_ref_arc AND vol >= tier.from
  --                     units = LEAST(vol, tier.to) - tier.from + 1
  --   RRC Tier Based:   units = LEAST(tier.to, v_ref_rrc) - GREATEST(vol, tier.from-1)
  --   Tier Range Based: match where vol falls in [tier.from, tier.to]
  -- ---------------------------------------------------------------
  FUNCTION compute_fixed_tier_db(
    p_volume            NUMBER,
    p_fixed             NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_tiers             t_tier_tab,
    p_range_based       VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result IS
    r         t_result;
    v_up      NUMBER := p_baseline*(1+NVL(p_up_pct,0)/100);
    v_lo      NUMBER := p_baseline*(1-NVL(p_dn_pct,0)/100);
    v_ref_arc NUMBER;
    v_ref_rrc NUMBER;
    v_adj     NUMBER := 0;
    v_units   NUMBER;
    v_eff_to  NUMBER;
    v_tier_rev NUMBER;
    v_bd      VARCHAR2(4000);
    i         PLS_INTEGER;
    v_is_arc  BOOLEAN;
  BEGIN
    IF p_volume > v_up THEN
      v_is_arc := TRUE;  r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN
      v_is_arc := FALSE; r.zone_label := 'RRC';
    ELSE
      r.zone_label         := 'Within Band';
      r.calculated_revenue := ROUND(p_fixed, 2);
      apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
      r.breakdown := 'Within deadband ['||v_lo||', '||v_up||'] => fixed '||p_fixed;
      RETURN r;
    END IF;

    v_ref_arc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_up END;
    v_ref_rrc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_lo END;

    i := p_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND p_tiers(i).direction = 'ARC' THEN
        IF p_range_based = 'Y' THEN
          -- Tier Range Based: vol falls in [tier.from, tier.to]
          IF p_volume >= p_tiers(i).volume_from AND
             (p_tiers(i).volume_to IS NULL OR p_volume <= p_tiers(i).volume_to) THEN
            v_tier_rev := ROUND(p_tiers(i).tier_amount, 2);
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd||p_tiers(i).tier_label||': range match => +'||v_tier_rev||CHR(10);
          END IF;
        ELSE
          IF p_tiers(i).volume_from IS NULL THEN
            v_eff_to   := NVL(p_tiers(i).volume_to, p_volume);
            v_units    := LEAST(p_volume, v_eff_to) - v_ref_arc;
            IF v_units > 0 THEN
              v_tier_rev := ROUND(v_units * p_tiers(i).tier_unit_rate, 2);
              v_adj := v_adj + v_tier_rev;
              v_bd  := v_bd||p_tiers(i).tier_label||': '||v_units||' x '||p_tiers(i).tier_unit_rate||' = +'||v_tier_rev||CHR(10);
            END IF;
          ELSIF p_tiers(i).volume_from >= v_ref_arc AND p_volume >= p_tiers(i).volume_from THEN
            v_eff_to   := NVL(p_tiers(i).volume_to, p_volume);
            v_units    := LEAST(p_volume, v_eff_to) - p_tiers(i).volume_from + 1;
            IF v_units > 0 THEN
              v_tier_rev := ROUND(v_units * p_tiers(i).tier_unit_rate, 2);
              v_adj := v_adj + v_tier_rev;
              v_bd  := v_bd||p_tiers(i).tier_label||': '||v_units||' x '||p_tiers(i).tier_unit_rate||' = +'||v_tier_rev||CHR(10);
            END IF;
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND p_tiers(i).direction = 'RRC' THEN
        IF p_range_based = 'Y' THEN
          -- Tier Range Based: vol falls in [tier.from, tier.to]
          IF p_volume >= p_tiers(i).volume_from AND
             (p_tiers(i).volume_to IS NULL OR p_volume <= p_tiers(i).volume_to) THEN
            v_tier_rev := ROUND(p_tiers(i).tier_amount, 2);
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||p_tiers(i).tier_label||': range match => -'||v_tier_rev||CHR(10);
          END IF;
        ELSE
          IF p_tiers(i).volume_from IS NULL THEN
            v_units := v_ref_rrc - p_volume;
          ELSE
            v_units := LEAST(NVL(p_tiers(i).volume_to, v_ref_rrc), v_ref_rrc)
                       - GREATEST(p_volume, p_tiers(i).volume_from - 1);
          END IF;
          IF v_units > 0 THEN
            v_tier_rev := ROUND(v_units * p_tiers(i).tier_unit_rate, 2);
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||p_tiers(i).tier_label||': '||v_units||' x '||p_tiers(i).tier_unit_rate||' = -'||v_tier_rev||CHR(10);
          END IF;
        END IF;
      END IF;
      i := p_tiers.NEXT(i);
    END LOOP;

    r.calculated_revenue := ROUND(p_fixed + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Fixed '||p_fixed||
                   ' (ref='||CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                                  THEN 'baseline' ELSE 'deadband' END||')'||CHR(10)||
                   v_bd||'Total = '||r.calculated_revenue;
    RETURN r;
  END compute_fixed_tier_db;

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
  ) RETURN t_result IS
    r      t_result;
    v_up   NUMBER := p_baseline * (1 + NVL(p_up_pct,0)/100);
    v_lo   NUMBER := p_baseline * (1 - NVL(p_dn_pct,0)/100);
    -- Base is always baseline × rate when deadband is active.
    -- revenueCalcFrom controls ARC/RRC reference point only, not base.
    v_base NUMBER := ROUND(p_baseline * p_rate, 2);
    v_adj  NUMBER := 0;
  BEGIN
    IF p_volume > v_up THEN
      v_adj := ROUND((p_volume - v_up) * NVL(p_arc_rate,0), 2);
      r.zone_label := 'ARC';
      r.breakdown  := 'Base('||p_baseline||' x '||p_rate||')='||v_base||
                      ' + ARC('||(p_volume-v_up)||' x '||p_arc_rate||')='||v_adj;
    ELSIF p_volume < v_lo THEN
      v_adj := -ROUND((v_lo - p_volume) * NVL(p_rrc_rate,0), 2);
      r.zone_label := 'RRC';
      r.breakdown  := 'Base('||p_baseline||' x '||p_rate||')='||v_base||
                      ' - RRC('||(v_lo-p_volume)||' x '||p_rrc_rate||')='||ABS(v_adj);
    ELSE
      r.zone_label := 'Within Band';
      r.breakdown  := 'Base='||v_base||' [within band '||v_lo||'-'||v_up||']';
    END IF;
    r.calculated_revenue := ROUND(v_base + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    RETURN r;
  END compute_flat_flat_db;

  -- ---------------------------------------------------------------
  -- BUG 3 FIX:
  --   1. v_base: BLVol uses baseline×rate, DBVol uses vol×rate
  --   2. Tier matching: same absolute volume approach as Bug 2 fix
  -- ---------------------------------------------------------------
  FUNCTION compute_flat_tier_db(
    p_volume            NUMBER,
    p_rate              NUMBER,
    p_baseline          NUMBER,
    p_up_pct            NUMBER,
    p_dn_pct            NUMBER,
    p_tiers             t_tier_tab,
    p_range_based       VARCHAR2 DEFAULT 'N',
    p_revenue_calc_from VARCHAR2 DEFAULT 'Deadband',
    p_mbg_applicable    VARCHAR2 DEFAULT 'No',
    p_mbg               NUMBER   DEFAULT NULL
  ) RETURN t_result IS
    r         t_result;
    v_up      NUMBER := p_baseline*(1+NVL(p_up_pct,0)/100);
    v_lo      NUMBER := p_baseline*(1-NVL(p_dn_pct,0)/100);
    v_ref_arc NUMBER;
    v_ref_rrc NUMBER;
    v_adj     NUMBER := 0;
    v_units   NUMBER;
    v_eff_to  NUMBER;
    v_tier_rev NUMBER;
    v_bd      VARCHAR2(4000);
    v_base    NUMBER;
    i         PLS_INTEGER;
    v_is_arc  BOOLEAN;
  BEGIN
    -- Base is always baseline × rate when deadband is active.
    -- revenueCalcFrom controls ARC/RRC reference point only, not base.
    v_base := ROUND(p_baseline * p_rate, 2);

    IF p_volume > v_up THEN
      v_is_arc := TRUE;  r.zone_label := 'ARC';
    ELSIF p_volume < v_lo THEN
      v_is_arc := FALSE; r.zone_label := 'RRC';
    ELSE
      r.zone_label         := 'Within Band';
      r.calculated_revenue := v_base;
      apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
      r.breakdown := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                          THEN p_baseline ELSE p_volume END ||
                     ' x '||p_rate||' = '||v_base||' [within band '||v_lo||'-'||v_up||']';
      RETURN r;
    END IF;

    v_ref_arc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_up END;
    v_ref_rrc := CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                      THEN p_baseline ELSE v_lo END;

    -- BUG 3 FIX 2: absolute volume tier matching (no offset)
    i := p_tiers.FIRST;
    WHILE i IS NOT NULL LOOP
      IF v_is_arc AND p_tiers(i).direction = 'ARC' THEN
        IF p_range_based = 'Y' THEN
          IF p_volume >= p_tiers(i).volume_from AND
             (p_tiers(i).volume_to IS NULL OR p_volume <= p_tiers(i).volume_to) THEN
            v_tier_rev := ROUND(p_tiers(i).tier_amount, 2);
            v_adj := v_adj + v_tier_rev;
            v_bd  := v_bd||p_tiers(i).tier_label||': range match => +'||v_tier_rev||CHR(10);
          END IF;
        ELSE
          IF p_tiers(i).volume_from IS NULL THEN
            v_eff_to   := NVL(p_tiers(i).volume_to, p_volume);
            v_units    := LEAST(p_volume, v_eff_to) - v_ref_arc;
            IF v_units > 0 THEN
              v_tier_rev := ROUND(v_units * p_tiers(i).tier_unit_rate, 2);
              v_adj := v_adj + v_tier_rev;
              v_bd  := v_bd||p_tiers(i).tier_label||': '||v_units||' x '||p_tiers(i).tier_unit_rate||' = +'||v_tier_rev||CHR(10);
            END IF;
          ELSIF p_tiers(i).volume_from >= v_ref_arc AND p_volume >= p_tiers(i).volume_from THEN
            v_eff_to   := NVL(p_tiers(i).volume_to, p_volume);
            v_units    := LEAST(p_volume, v_eff_to) - p_tiers(i).volume_from + 1;
            IF v_units > 0 THEN
              v_tier_rev := ROUND(v_units * p_tiers(i).tier_unit_rate, 2);
              v_adj := v_adj + v_tier_rev;
              v_bd  := v_bd||p_tiers(i).tier_label||': '||v_units||' x '||p_tiers(i).tier_unit_rate||' = +'||v_tier_rev||CHR(10);
            END IF;
          END IF;
        END IF;
      ELSIF NOT v_is_arc AND p_tiers(i).direction = 'RRC' THEN
        IF p_range_based = 'Y' THEN
          IF p_volume >= p_tiers(i).volume_from AND
             (p_tiers(i).volume_to IS NULL OR p_volume <= p_tiers(i).volume_to) THEN
            v_tier_rev := ROUND(p_tiers(i).tier_amount, 2);
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||p_tiers(i).tier_label||': range match => -'||v_tier_rev||CHR(10);
          END IF;
        ELSE
          IF p_tiers(i).volume_from IS NULL THEN
            v_units := v_ref_rrc - p_volume;
          ELSE
            v_units := LEAST(NVL(p_tiers(i).volume_to, v_ref_rrc), v_ref_rrc)
                       - GREATEST(p_volume, p_tiers(i).volume_from - 1);
          END IF;
          IF v_units > 0 THEN
            v_tier_rev := ROUND(v_units * p_tiers(i).tier_unit_rate, 2);
            v_adj := v_adj - v_tier_rev;
            v_bd  := v_bd||p_tiers(i).tier_label||': '||v_units||' x '||p_tiers(i).tier_unit_rate||' = -'||v_tier_rev||CHR(10);
          END IF;
        END IF;
      END IF;
      i := p_tiers.NEXT(i);
    END LOOP;

    r.calculated_revenue := ROUND(v_base + v_adj, 2);
    apply_mbg(r.calculated_revenue, p_mbg_applicable, p_mbg, r.final_billing_amount, r.mbg_override_flag);
    r.breakdown := 'Base('||
                   CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                        THEN p_baseline ELSE p_volume END ||
                   ' x '||p_rate||')='||v_base||
                   ' (ref='||CASE WHEN p_revenue_calc_from IN ('Baseline','Baseline Volume')
                                  THEN 'baseline' ELSE 'deadband' END||')'||CHR(10)||
                   v_bd||'Total = '||r.calculated_revenue;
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
        -- BUG 1 FIX: pass revenue_calc_from so BLVol uses baseline as adj reference
        v_res := compute_fixed_flat_db(
          v_eval_vol, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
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
    v_r t_result; v_slabs t_slab_tab; v_tiers t_tier_tab; v_i PLS_INTEGER;
    PROCEDURE assert_eq(p_name VARCHAR2, p_got NUMBER, p_exp NUMBER) IS
    BEGIN
      IF ROUND(p_got,2) = ROUND(p_exp,2) THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('  PASS  '|| RPAD(p_name,60) ||' = '|| p_got);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('  FAIL  '|| RPAD(p_name,60) ||' got '|| p_got ||' expected '|| p_exp);
      END IF;
    END;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('PKG_OC_CALC -- self-test');
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');

    -- Existing: compute_flat with MBG
    v_r := compute_flat(500,  12, 'Yes', 12000);
    assert_eq('Flat V=500  MBG=12000 (MBG kicks in)',           v_r.final_billing_amount, 12000);
    v_r := compute_flat(1500, 12, 'Yes', 12000);
    assert_eq('Flat V=1500 MBG=12000 (above MBG)',              v_r.final_billing_amount, 18000);

    -- Existing: compute_flat_flat_db
    v_r := compute_flat_flat_db(12000, 5, 10000, 10, 10, 2, 1, 'Baseline Volume');
    assert_eq('flat_flat_db BLVol ARC V=12000 (baseline base)', v_r.final_billing_amount, 52000);
    v_r := compute_flat_flat_db(8000,  5, 10000, 10, 10, 2, 1, 'Baseline Volume');
    assert_eq('flat_flat_db BLVol RRC V=8000  (baseline base)', v_r.final_billing_amount, 49000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Bug 1 fix: compute_fixed_flat_db BLVol ----');
    -- baseline=4000 up=10%(vUp=4400) dn=5%(vLo=3800) fixed=15000 arc=11 rrc=12

    -- DBVol ARC: adj = (4600-4400)×11 = 2200 → 17200
    v_r := compute_fixed_flat_db(4600, 15000, 4000, 10, 5, 11, 12, 'Deadband');
    assert_eq('fixed_flat_db DBVol ARC: 15000+(4600-4400)x11', v_r.final_billing_amount, 17200);

    -- BLVol ARC: adj = (4600-4000)×11 = 6600 → 21600
    v_r := compute_fixed_flat_db(4600, 15000, 4000, 10, 5, 11, 12, 'Baseline Volume');
    assert_eq('fixed_flat_db BLVol ARC: 15000+(4600-4000)x11', v_r.final_billing_amount, 21600);

    -- DBVol RRC: adj = (3800-3500)×12 = 3600 → 11400 → MBG 12000
    v_r := compute_fixed_flat_db(3500, 15000, 4000, 10, 5, 11, 12, 'Deadband', 'Yes', 12000);
    assert_eq('fixed_flat_db DBVol RRC: MBG applies',           v_r.final_billing_amount, 12000);

    -- BLVol RRC: adj = (4000-3500)×12 = 6000 → 9000 → MBG 12000
    v_r := compute_fixed_flat_db(3500, 15000, 4000, 10, 5, 11, 12, 'Baseline Volume', 'Yes', 12000);
    assert_eq('fixed_flat_db BLVol RRC: 15000-6000=9000 MBG',  v_r.final_billing_amount, 12000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Bug 2 fix: compute_fixed_tier_db absolute matching --');
    -- baseline=4000 up=10%(vUp=4400) dn=5%(vLo=3800) fixed=15000
    -- ARC Tier0(BLVol zone): from=4001 to=4400 rate=50
    -- ARC Tier1: from=4401 to=4800 rate=45
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=0;
      v_tiers(v_i).tier_label:='ARC T0'; v_tiers(v_i).volume_from:=4001;
      v_tiers(v_i).volume_to:=4400;      v_tiers(v_i).tier_unit_rate:=50;
      v_tiers(v_i).tier_amount:=NULL;    v_tiers(v_i).unit_rate_change_pct:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC T1'; v_tiers(v_i).volume_from:=4401;
      v_tiers(v_i).volume_to:=4800;      v_tiers(v_i).tier_unit_rate:=45;
      v_tiers(v_i).tier_amount:=NULL;    v_tiers(v_i).unit_rate_change_pct:=NULL;

    -- DBVol: only Tier1 applies (from=4401 >= vUp=4400); 200 units × 45 = 9000
    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('fixed_tier_db DBVol ARC: 15000+200x45=24000',   v_r.final_billing_amount, 24000);

    -- BLVol: Tier0(4001-4400=400u×50=20000) + Tier1(4401-4600=200u×45=9000)
    v_r := compute_fixed_tier_db(4600, 15000, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume');
    assert_eq('fixed_tier_db BLVol ARC: 15000+20000+9000=44000',v_r.final_billing_amount, 44000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- Bug 3 fix: compute_flat_tier_db BLVol base + matching --');
    -- rate=50, same tiers as above

    -- DBVol: base=4000×50=200000 (baseline); Tier1 only: 200×45=9000 → 209000
    v_r := compute_flat_tier_db(4600, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('flat_tier_db DBVol ARC: 4000x50+200x45=209000', v_r.final_billing_amount, 209000);

    -- BLVol: base=4000×50=200000; Tier0(400×50=20000)+Tier1(200×45=9000) → 229000
    v_r := compute_flat_tier_db(4600, 50, 4000, 10, 5, v_tiers, 'N', 'Baseline Volume');
    assert_eq('flat_tier_db BLVol ARC: 4000x50+20000+9000=229000',v_r.final_billing_amount, 229000);

    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('-- NULL volume_from: tiers without volume boundaries --');
    v_tiers.DELETE; v_i := 0;
    v_i := v_i+1; v_tiers(v_i).direction:='ARC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='ARC Tier 1'; v_tiers(v_i).volume_from:=NULL;
      v_tiers(v_i).volume_to:=NULL;           v_tiers(v_i).tier_unit_rate:=45;
      v_tiers(v_i).tier_amount:=NULL;         v_tiers(v_i).unit_rate_change_pct:=NULL;
    v_i := v_i+1; v_tiers(v_i).direction:='RRC'; v_tiers(v_i).tier_no:=1;
      v_tiers(v_i).tier_label:='RRC Tier 1'; v_tiers(v_i).volume_from:=NULL;
      v_tiers(v_i).volume_to:=NULL;           v_tiers(v_i).tier_unit_rate:=40;
      v_tiers(v_i).tier_amount:=NULL;         v_tiers(v_i).unit_rate_change_pct:=NULL;

    -- Vol=5000 > v_up=4400(DBVol); v_units=5000-4400=600; base=4000x50=200000; +600x45=27000 → 227000
    v_r := compute_flat_tier_db(5000, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('flat_tier_db NULL vf ARC: 200000+600x45=227000',   v_r.final_billing_amount, 227000);

    -- Vol=3500 < v_lo=3800(DBVol); v_units=3800-3500=300; base=200000; -300x40=12000 → 188000
    v_r := compute_flat_tier_db(3500, 50, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('flat_tier_db NULL vf RRC: 200000-300x40=188000',   v_r.final_billing_amount, 188000);

    -- fixed: Vol=5000 > v_up=4400; v_units=600; 15000+600x45=42000
    v_r := compute_fixed_tier_db(5000, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('fixed_tier_db NULL vf ARC: 15000+600x45=42000',    v_r.final_billing_amount, 42000);

    -- fixed: Vol=3500 < v_lo=3800; v_units=300; 15000-300x40=3000
    v_r := compute_fixed_tier_db(3500, 15000, 4000, 10, 5, v_tiers, 'N', 'Deadband');
    assert_eq('fixed_tier_db NULL vf RRC: 15000-300x40=3000',     v_r.final_billing_amount, 3000);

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

PROMPT
PROMPT ============================================================
PROMPT  17_fix_pkg_calc_v2.sql complete.
PROMPT  Run self-test: SET SERVEROUTPUT ON; EXEC pkg_oc_calc.self_test;
PROMPT ============================================================
