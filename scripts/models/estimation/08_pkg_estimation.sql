--==============================================================
-- models/estimation/08_pkg_estimation.sql
-- O2C Platform — Estimation Business Logic: pkg_oc_estimation
--
-- Procedures / Functions:
--   compute_vol_rev   — revenue for one volume line / period
--   compute_pnl       — full monthly P&L snapshot
--   save_estimation   — recompute P&L, stamp updated_on
--   submit_estimation — Draft → PendingL1
--   approve_estimation — PendingL1→PendingL2 (L1), PendingL2→Approved (L2)
--   reject_estimation — any pending → Rejected
--   cancel_estimation — any active → Cancelled
--   copy_estimation   — new Draft copy; locks source; returns new id
--
-- P&L formula chain:
--   ALL models: LABOR_REV + OTHER_REV = GROSS_REVENUE
--   Volume:     VOL_REV is a capacity/billing metric only — not included in GROSS_REVENUE
--   GROSS_REVENUE - DISCOUNT                     = NET_REVENUE
--   NET_REVENUE - TOTAL_DIRECT_COST              = DIRECT_GM
--   DIRECT_GM - GI%costs                         = GROSS_MARGIN
--   GROSS_MARGIN - SGA_COST                      = OPERATING_MARGIN
--
-- Depends on: all estimation DDL scripts, core/05_pkg_calc.sql
--==============================================================
SET DEFINE OFF

CREATE OR REPLACE PACKAGE pkg_oc_estimation AS

  C_STD_DAYS CONSTANT PLS_INTEGER := 21;
  C_STD_HRS  CONSTANT PLS_INTEGER := 8;

  -- Compute estimated volume revenue for one OC_EST_VOL_LINE in one period.
  -- Reads rate config from OC_RC_VOL_LINE / SLAB / TIER via pkg_oc_calc.
  -- Writes the result back to OC_EST_VOL_MONTHLY.EST_REVENUE.
  -- Returns the computed revenue (0 when no estimated volume entered).
  FUNCTION compute_vol_rev(
    p_line_id     IN NUMBER,
    p_period_year IN NUMBER,
    p_period_month IN NUMBER
  ) RETURN NUMBER;

  -- Regenerate complete monthly P&L for an estimation.
  -- Deletes and repopulates OC_EST_PNL_MONTHLY.
  -- Trigger points: Save, Submit, each Approve.
  PROCEDURE compute_pnl(
    p_estimation_id IN NUMBER,
    p_computed_by   IN VARCHAR2
  );

  -- Recompute P&L and touch updated timestamps.
  PROCEDURE save_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2
  );

  -- Draft → PendingL1.  Raises exception if not in Draft status.
  PROCEDURE submit_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2
  );

  -- PendingL1 → PendingL2 (p_level=1) or PendingL2 → Approved (p_level=2).
  -- On final approval: version is bumped to next major (e.g. V0.002 → V1.000).
  -- A history snapshot is written to OC_ESTIMATION_HISTORY.
  PROCEDURE approve_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2,
    p_level         IN NUMBER   DEFAULT 1,
    p_comments      IN VARCHAR2 DEFAULT NULL
  );

  -- Move any non-terminal status to Rejected.
  PROCEDURE reject_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2,
    p_reason        IN VARCHAR2
  );

  -- Move any non-terminal status to Cancelled.
  PROCEDURE cancel_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2,
    p_reason        IN VARCHAR2 DEFAULT NULL
  );

  -- Clone an estimation as a new Draft.
  -- Source is locked (IS_LATEST='N').
  -- New version = next minor of source (e.g. V0.001 → V0.002).
  -- p_new_model (optional) changes the revenue model on the copy. Allowed only
  -- when no contract is tied to the source; when the model changes the linked
  -- rate card is dropped (must be re-linked) and model-specific lines are skipped.
  -- Returns the new ESTIMATION_ID.
  FUNCTION copy_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2,
    p_new_model     IN VARCHAR2 DEFAULT NULL
  ) RETURN NUMBER;

  -- Public version-lock guard for use by the section write handlers (RLS, OCR,
  -- GI, Volume, Adjust, …). Raises -20105 when the estimation is a superseded
  -- version (is_latest='N') and -20101 when its status is not editable, so that
  -- every child-entity write path enforces the same lock as the header, not
  -- just the detail page. No-op (returns cleanly) when the estimation is
  -- editable.
  PROCEDURE assert_editable(p_estimation_id IN NUMBER);

END pkg_oc_estimation;
/
SHOW ERRORS


CREATE OR REPLACE PACKAGE BODY pkg_oc_estimation AS

  -- ================================================================
  -- Private helper: determine contract YEAR_INDEX for a period date.
  --   0 = transition period (period_date <= transition_end_date)
  --   1 = first post-transition year (months 1-12)
  --   2 = second year, ... max 7
  -- ================================================================
  FUNCTION get_year_index(
    p_period_date    IN DATE,
    p_start_date     IN DATE,
    p_trans_end_date IN DATE
  ) RETURN NUMBER IS
    v_ref_date DATE;
    v_months   NUMBER;
  BEGIN
    IF p_trans_end_date IS NOT NULL
       AND TRUNC(p_period_date, 'MM') <= TRUNC(p_trans_end_date, 'MM') THEN
      RETURN 0;
    END IF;
    -- Reference: end of transition month, or the month before start_date
    v_ref_date := NVL(TRUNC(p_trans_end_date, 'MM'), ADD_MONTHS(TRUNC(p_start_date, 'MM'), -1));
    v_months   := MONTHS_BETWEEN(TRUNC(p_period_date, 'MM'), v_ref_date);
    RETURN LEAST(7, GREATEST(1, CEIL(v_months / 12)));
  END get_year_index;

  -- ================================================================
  -- Private: increment minor version  V0.001 → V0.002
  -- ================================================================
  FUNCTION next_draft_ver(p_ver IN VARCHAR2) RETURN VARCHAR2 IS
    v_dot PLS_INTEGER := INSTR(p_ver, '.');
    v_maj NUMBER      := TO_NUMBER(SUBSTR(p_ver, 2, v_dot - 2));
    v_min NUMBER      := TO_NUMBER(SUBSTR(p_ver, v_dot + 1));
  BEGIN
    RETURN 'V' || v_maj || '.' || LPAD(v_min + 1, 3, '0');
  END next_draft_ver;

  -- ================================================================
  -- Private: bump major, reset minor  V0.002 → V1.000
  -- ================================================================
  FUNCTION next_approved_ver(p_ver IN VARCHAR2) RETURN VARCHAR2 IS
    v_dot PLS_INTEGER := INSTR(p_ver, '.');
    v_maj NUMBER      := TO_NUMBER(SUBSTR(p_ver, 2, v_dot - 2));
  BEGIN
    RETURN 'V' || (v_maj + 1) || '.000';
  END next_approved_ver;

  -- ================================================================
  -- Private: fetch COLA factors for a country+year_index pair.
  --   contractor_cola OUT  — compounding rate for contractor cost
  --   rate_discount OUT    — annual discount applied to bill rate
  -- ================================================================
  PROCEDURE get_cola(
    p_estimation_id IN  NUMBER,
    p_country_id    IN  NUMBER,
    p_year_index    IN  NUMBER,
    x_contractor    OUT NUMBER,
    x_rate_disc     OUT NUMBER
  ) IS
  BEGIN
    SELECT NVL(cc.contractor_cola_pct,      0),
           NVL(cc.annual_rate_discount_pct, 0)
      INTO x_contractor, x_rate_disc
      FROM oc_est_gi_country_cola cc
      JOIN oc_est_gi_country      gc  ON cc.gi_country_id = gc.gi_country_id
     WHERE gc.estimation_id = p_estimation_id
       AND gc.country_id    = p_country_id
       AND cc.year_index    = p_year_index;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      x_contractor := 0;
      x_rate_disc  := 0;
  END get_cola;

  -- ================================================================
  -- Private: raise if estimation is not in an editable state.
  -- ================================================================
  PROCEDURE guard_editable(p_estimation_id IN NUMBER) IS
    v_status oc_estimation.status%TYPE;
    v_latest oc_estimation.is_latest%TYPE;
  BEGIN
    SELECT status, is_latest INTO v_status, v_latest
      FROM oc_estimation
     WHERE estimation_id = p_estimation_id;
    -- A superseded version (a newer copy exists) is locked regardless of status.
    IF v_latest = 'N' THEN
      RAISE_APPLICATION_ERROR(-20105,
        'Estimation ' || p_estimation_id ||
        ' is a superseded version — locked. Edit the latest version instead.');
    END IF;
    IF v_status NOT IN ('Draft','PendingL1','PendingL2') THEN
      RAISE_APPLICATION_ERROR(-20101,
        'Estimation ' || p_estimation_id || ' is ' || v_status || ' — cannot modify.');
    END IF;
  END guard_editable;

  -- Public wrapper over guard_editable so ORDS section write handlers (which
  -- cannot see the private proc) can enforce the version lock server-side.
  PROCEDURE assert_editable(p_estimation_id IN NUMBER) IS
  BEGIN
    guard_editable(p_estimation_id);
  END assert_editable;

  -- ================================================================
  -- compute_vol_rev
  -- ================================================================
  FUNCTION compute_vol_rev(
    p_line_id     IN NUMBER,
    p_period_year IN NUMBER,
    p_period_month IN NUMBER
  ) RETURN NUMBER IS
    v_vol_line  oc_est_vol_line%ROWTYPE;
    v_rc_line   oc_rc_vol_line%ROWTYPE;
    v_est_vol   NUMBER := 0;
    v_eval_vol  NUMBER := 0;
    v_revenue   NUMBER := 0;
    v_res       pkg_oc_calc.t_result;
    v_slabs     pkg_oc_calc.t_slab_tab;
    v_tiers     pkg_oc_calc.t_tier_tab;
    v_i         PLS_INTEGER := 0;
  BEGIN
    SELECT * INTO v_vol_line FROM oc_est_vol_line WHERE line_id = p_line_id;
    -- Always resolve to the CURRENT rate card's line for this item (matches calc breakdown logic).
    -- MAX(line_id) picks the most recently inserted line when orphan lines exist from pre-UPSERT era.
    -- Falls back to rate_card_line_id only when the estimation has no linked rate card.
    SELECT * INTO v_rc_line FROM oc_rc_vol_line
     WHERE line_id = NVL(
             (SELECT MAX(rcl.line_id)
                FROM oc_rc_vol_line rcl
                JOIN oc_estimation  est ON est.rate_card_id = rcl.rate_card_id
               WHERE est.estimation_id = v_vol_line.estimation_id
                 AND rcl.item_id       = v_vol_line.item_id),
             v_vol_line.rate_card_line_id);

    -- Estimated volume for this period (NULL = not entered yet → 0)
    BEGIN
      SELECT NVL(est_volume, 0) INTO v_est_vol
        FROM oc_est_vol_monthly
       WHERE line_id = p_line_id AND period_year = p_period_year AND period_month = p_period_month;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN v_est_vol := 0;
    END;

    -- For quarterly adhoc: sum the quarter's estimated volumes
    IF v_rc_line.quarterly_adhoc = 'Yes' THEN
      SELECT NVL(SUM(m2.est_volume), 0)
        INTO v_eval_vol
        FROM oc_est_vol_monthly m2
        JOIN oc_est_vol_line    l2 ON m2.line_id = l2.line_id
       WHERE l2.estimation_id      = v_vol_line.estimation_id
         AND l2.rate_card_line_id  = v_vol_line.rate_card_line_id
         AND m2.period_year        = p_period_year
         AND CEIL(m2.period_month / 3) = CEIL(p_period_month / 3);
    ELSE
      v_eval_vol := v_est_vol;
    END IF;

    IF v_eval_vol = 0 THEN
      UPDATE oc_est_vol_monthly
         SET est_revenue = 0, updated_on = SYSTIMESTAMP
       WHERE line_id = p_line_id AND period_year = p_period_year AND period_month = p_period_month;
      RETURN 0;
    END IF;

    -- Dispatch to pkg_oc_calc
    IF v_rc_line.rate_type = 'Flat' THEN
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        v_res := pkg_oc_calc.compute_flat(v_eval_vol, v_rc_line.rate,
                   v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        v_res := pkg_oc_calc.compute_flat_flat_db(
          v_eval_vol, v_rc_line.rate, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          NVL(v_rc_line.revenue_calc_from, 'Entered Volume'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSE
        FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                         unit_rate_change_pct, tier_unit_rate, tier_amount
                    FROM oc_rc_vol_tier WHERE line_id = v_rc_line.line_id ORDER BY direction, tier_no) LOOP
          v_i := v_i + 1;
          v_tiers(v_i).direction := t.direction; v_tiers(v_i).tier_no := t.tier_no;
          v_tiers(v_i).tier_label := t.tier_label; v_tiers(v_i).volume_from := t.volume_from;
          v_tiers(v_i).volume_to := t.volume_to; v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
          v_tiers(v_i).tier_unit_rate := t.tier_unit_rate; v_tiers(v_i).tier_amount := t.tier_amount;
        END LOOP;
        v_res := pkg_oc_calc.compute_flat_tier_db(
          v_eval_vol, v_rc_line.rate, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
          CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      END IF;

    ELSIF v_rc_line.rate_type IN ('Slab Incremental','Slab Bulk') THEN
      FOR s IN (SELECT slab_no, volume_from, volume_to, slab_rate
                  FROM oc_rc_vol_slab WHERE line_id = v_rc_line.line_id ORDER BY slab_no) LOOP
        v_i := v_i + 1;
        v_slabs(v_i).slab_no := s.slab_no; v_slabs(v_i).volume_from := s.volume_from;
        v_slabs(v_i).volume_to := s.volume_to; v_slabs(v_i).slab_rate := s.slab_rate;
      END LOOP;
      IF v_rc_line.rate_type = 'Slab Incremental' THEN
        v_res := pkg_oc_calc.compute_slab_incr(v_eval_vol, v_slabs,
                   v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSE
        v_res := pkg_oc_calc.compute_slab_bulk(v_eval_vol, v_slabs,
                   v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      END IF;

    ELSIF v_rc_line.rate_type = 'Fixed Amount' THEN
      IF v_rc_line.deadband_applicable = 'No' OR v_rc_line.deadband_type IS NULL THEN
        v_res := pkg_oc_calc.compute_fixed_no_db(v_eval_vol, v_rc_line.fixed_amount,
                   v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      ELSIF v_rc_line.deadband_type = 'Flat' THEN
        v_res := pkg_oc_calc.compute_fixed_flat_db(
          v_eval_vol, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct,
          v_rc_line.arc_unit_rate, v_rc_line.rrc_unit_rate,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount,
          p_rate => v_rc_line.rate);
      ELSE
        FOR t IN (SELECT direction, tier_no, tier_label, volume_from, volume_to,
                         unit_rate_change_pct, tier_unit_rate, tier_amount
                    FROM oc_rc_vol_tier WHERE line_id = v_rc_line.line_id ORDER BY direction, tier_no) LOOP
          v_i := v_i + 1;
          v_tiers(v_i).direction := t.direction; v_tiers(v_i).tier_no := t.tier_no;
          v_tiers(v_i).tier_label := t.tier_label; v_tiers(v_i).volume_from := t.volume_from;
          v_tiers(v_i).volume_to := t.volume_to; v_tiers(v_i).unit_rate_change_pct := t.unit_rate_change_pct;
          v_tiers(v_i).tier_unit_rate := t.tier_unit_rate; v_tiers(v_i).tier_amount := t.tier_amount;
        END LOOP;
        v_res := pkg_oc_calc.compute_fixed_tier_db(
          v_eval_vol, v_rc_line.fixed_amount, v_rc_line.baseline_volume,
          v_rc_line.upside_pct, v_rc_line.downside_pct, v_tiers,
          CASE v_rc_line.deadband_type WHEN 'Tier Range Based' THEN 'Y' ELSE 'N' END,
          NVL(v_rc_line.revenue_calc_from, 'Deadband'),
          v_rc_line.mbg_applicable, v_rc_line.mbg_amount);
      END IF;
    END IF;

    v_revenue := NVL(v_res.final_billing_amount, 0);

    UPDATE oc_est_vol_monthly
       SET est_revenue = v_revenue, updated_on = SYSTIMESTAMP
     WHERE line_id = p_line_id AND period_year = p_period_year AND period_month = p_period_month;

    RETURN v_revenue;
  END compute_vol_rev;


  -- ================================================================
  -- compute_pnl
  -- ================================================================
  PROCEDURE compute_pnl(
    p_estimation_id IN NUMBER,
    p_computed_by   IN VARCHAR2
  ) IS
    -- Estimation header
    v_est           oc_estimation%ROWTYPE;

    -- Period loop
    v_cur           DATE;
    v_end_mo        DATE;
    v_year          NUMBER;
    v_month         NUMBER;
    v_midx          NUMBER := 0;
    v_yidx          NUMBER;

    -- COLA factors (fetched per RLS line country)
    v_contr_cola    NUMBER;
    v_rate_disc     NUMBER;
    v_eff_rate      NUMBER;
    v_eff_cost      NUMBER;
    v_cola_pow      NUMBER;  -- (1+cola%)^max(0,year_idx-1)

    -- HC proration for partial months
    v_days_in_month NUMBER;
    v_act_start_day NUMBER;
    v_act_end_day   NUMBER;
    v_prorate       NUMBER;

    -- HC
    v_hc            NUMBER;
    v_hc_monthly    NUMBER;
    v_is_override   CHAR(1);

    -- Period accumulators
    v_hc_total      NUMBER;
    v_billed_hrs    NUMBER;
    v_working_hrs   NUMBER;
    v_labor_rev     NUMBER;
    v_vol_rev       NUMBER;
    v_fixed_rev     NUMBER;
    v_other_rev     NUMBER;
    v_oth_dir_lab   NUMBER;
    v_oth_dir_nlab  NUMBER;
    v_gross_rev     NUMBER;
    v_discount      NUMBER;
    v_net_rev       NUMBER;
    v_res_cost      NUMBER;
    v_total_direct  NUMBER;
    v_direct_gm     NUMBER;
    v_travel        NUMBER;
    v_contingency   NUMBER;
    v_commission    NUMBER;
    v_innovation    NUMBER;
    v_mgmt_oh       NUMBER;
    v_gross_margin  NUMBER;
    v_sga           NUMBER;
    v_total_cost    NUMBER;
    v_oper_margin   NUMBER;

    -- General inputs for this year index
    v_gi            oc_est_general_input%ROWTYPE;
    v_gi_found      BOOLEAN;

    -- Discount from OC_EST_ADJUST_REVENUE
    v_adj_disc_pct  NUMBER := NULL;
    v_adj_apply_uni CHAR(1);

    -- Fixed revenue lookup
    v_milestone_rev NUMBER;

    -- Other cost amount
    v_cost_amount   NUMBER;

    -- Employee monthly cost lookup from Corp Rate Master
    v_cost_month    NUMBER;

  BEGIN
    SELECT * INTO v_est FROM oc_estimation WHERE estimation_id = p_estimation_id;

    -- Fetch discount config once
    BEGIN
      SELECT NVL(discount_pct, 0), NVL(apply_uniformly, 'N')
        INTO v_adj_disc_pct, v_adj_apply_uni
        FROM oc_est_adjust_revenue
       WHERE estimation_id = p_estimation_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_adj_disc_pct  := 0;
        v_adj_apply_uni := 'N';
    END;

    -- Clear existing P&L rows for this estimation
    DELETE FROM oc_est_pnl_monthly WHERE estimation_id = p_estimation_id;

    -- Iterate over every month in the contract period
    v_cur    := TRUNC(v_est.start_date, 'MM');
    v_end_mo := TRUNC(v_est.end_date,   'MM');

    WHILE v_cur <= v_end_mo LOOP
      v_midx  := v_midx + 1;
      v_year  := EXTRACT(YEAR  FROM v_cur);
      v_month := EXTRACT(MONTH FROM v_cur);
      v_yidx  := get_year_index(v_cur, v_est.start_date, v_est.transition_end_date);

      -- Zero accumulators
      v_hc_total     := 0;  v_billed_hrs   := 0;  v_working_hrs  := 0;
      v_labor_rev    := 0;  v_vol_rev      := 0;  v_fixed_rev    := 0;
      v_other_rev    := 0;  v_oth_dir_lab  := 0;  v_oth_dir_nlab := 0;
      v_res_cost     := 0;

      -- ---- [1] RLS contributions --------------------------------
      FOR rls IN (
        SELECT r.line_id, r.role_id, r.resource_type, r.billing_status,
               r.resource_count, r.allocation_pct, r.utilization_pct,
               r.billable_hrs_per_day, r.bill_rate_per_hr,
               r.corp_rate_per_hr, r.cost_rate_per_hr,
               r.contractor_cost_per_hr, r.country_id,
               r.eff_start_date, r.transition_end_date AS line_trans_end,
               r.eff_end_date, r.rc_labor_line_id
          FROM oc_est_rls_line r
         WHERE r.estimation_id = p_estimation_id
           AND r.is_active     = 'Y'
      ) LOOP
        -- Skip if period is outside this line's effective dates
        IF v_cur < TRUNC(rls.eff_start_date, 'MM') THEN CONTINUE; END IF;
        IF rls.eff_end_date IS NOT NULL
           AND v_cur > TRUNC(rls.eff_end_date, 'MM') THEN CONTINUE; END IF;

        -- Proration: active days in month / total days in month
        v_days_in_month := TO_NUMBER(TO_CHAR(LAST_DAY(v_cur), 'DD'));
        v_act_start_day := CASE WHEN TRUNC(rls.eff_start_date, 'MM') = v_cur
                                THEN EXTRACT(DAY FROM rls.eff_start_date) ELSE 1 END;
        v_act_end_day   := CASE WHEN rls.eff_end_date IS NOT NULL
                                     AND TRUNC(rls.eff_end_date, 'MM') = v_cur
                                THEN EXTRACT(DAY FROM rls.eff_end_date)
                                ELSE v_days_in_month END;
        v_prorate := (v_act_end_day - v_act_start_day + 1) / v_days_in_month;

        -- Headcount
        BEGIN
          SELECT headcount, is_override
            INTO v_hc_monthly, v_is_override
            FROM oc_est_rls_monthly
           WHERE line_id = rls.line_id AND period_year = v_year AND period_month = v_month;
          v_hc := CASE WHEN v_is_override = 'Y' THEN v_hc_monthly
                       ELSE rls.resource_count * NVL(rls.allocation_pct, 100) / 100 * v_prorate END;
        EXCEPTION
          WHEN NO_DATA_FOUND THEN
            v_hc := rls.resource_count * NVL(rls.allocation_pct, 100) / 100 * v_prorate;
        END;

        -- COLA factors for this country + year
        get_cola(p_estimation_id, rls.country_id, v_yidx, v_contr_cola, v_rate_disc);
        v_cola_pow := POWER(1 + v_rate_disc / 100, GREATEST(0, v_yidx - 1));

        -- Labor Revenue: bill_rate_per_hr × hours for ALL models.
        -- This is the P&L gross revenue driver across all model types.
        IF rls.billing_status = 'Billable' THEN
          v_eff_rate   := NVL(rls.bill_rate_per_hr, 0)
                          * POWER(1 - v_rate_disc / 100, GREATEST(0, v_yidx - 1));
          v_billed_hrs := v_billed_hrs +
                          v_hc * NVL(rls.billable_hrs_per_day, C_STD_HRS)
                               * C_STD_DAYS * NVL(rls.utilization_pct, 100) / 100;
          v_labor_rev  := v_labor_rev +
                          ROUND(v_hc * NVL(rls.billable_hrs_per_day, C_STD_HRS)
                                * C_STD_DAYS * NVL(rls.utilization_pct, 100) / 100
                                * v_eff_rate, 2);
        END IF;

        -- Working hours (all lines)
        v_working_hrs := v_working_hrs + v_hc * C_STD_HRS * C_STD_DAYS;
        v_hc_total    := v_hc_total + v_hc;

        -- Resource Cost: all resources (Billable and Non-Billable) incur cost.
        IF rls.resource_type = 'Contractor' THEN
          -- Contractor: use contractor_cost_per_hr first, then corp_rate_per_hr (user-entered
          -- in the Corp Cost / HR field for contractors), then cost_rate_per_hr as last resort.
          v_eff_cost := NVL(rls.contractor_cost_per_hr,
                        NVL(rls.corp_rate_per_hr,
                        NVL(rls.cost_rate_per_hr, 0)))
                        * POWER(1 + v_contr_cola / 100, GREATEST(0, v_yidx - 1));
          v_res_cost := v_res_cost +
                        ROUND(v_hc * C_STD_HRS * C_STD_DAYS * v_eff_cost, 2);
        ELSE
          -- Employee/Subcontractor: cost_per_month from Corp Rate Master, filtered by
          -- role/country/currency so INR and USD entries do not mix.
          -- Fallback to stored corp_rate_per_hr × std hours if no master entry found.
          BEGIN
            SELECT NVL(cost_per_month, 0)
              INTO v_cost_month
              FROM oc_corp_rate_master
             WHERE role_id       = rls.role_id
               AND country_id    = rls.country_id
               AND currency_code = v_est.currency_code
               AND status        = 'Active'
               AND SYSDATE BETWEEN effective_start_date
                               AND NVL(effective_end_date, DATE '9999-12-31')
               AND ROWNUM = 1;
          EXCEPTION
            WHEN NO_DATA_FOUND THEN
              v_cost_month := NVL(rls.corp_rate_per_hr, NVL(rls.cost_rate_per_hr, 0))
                              * C_STD_HRS * C_STD_DAYS;
          END;
          v_res_cost := v_res_cost + ROUND(v_hc * v_cost_month, 2);
        END IF;

      END LOOP;  -- RLS

      -- ---- [2] Volume Revenue (Volume model only) ---------------
      IF v_est.model = 'Volume' THEN
        FOR vl IN (SELECT line_id FROM oc_est_vol_line
                    WHERE estimation_id = p_estimation_id AND is_active = 'Y') LOOP
          v_vol_rev := v_vol_rev + NVL(compute_vol_rev(vl.line_id, v_year, v_month), 0);
        END LOOP;
      END IF;

      -- ---- [3] Fixed Revenue (not used for Capacity/Milestone P&L) ------
      -- Milestone fixed_amounts drive the billing/accrual schedule (oc_rc_milestone)
      -- but gross revenue for all models is computed from RLS labor rates above.
      v_fixed_rev := 0;

      -- ---- [4] Other Cost / Revenue lines -----------------------
      FOR oc IN (
        SELECT o.cost_id, o.category
          FROM oc_est_other_cost o
         WHERE o.estimation_id = p_estimation_id AND o.is_active = 'Y'
      ) LOOP
        BEGIN
          SELECT NVL(amount, 0) INTO v_cost_amount
            FROM oc_est_other_cost_monthly
           WHERE cost_id = oc.cost_id AND period_year = v_year AND period_month = v_month;
        EXCEPTION
          WHEN NO_DATA_FOUND THEN v_cost_amount := 0;
        END;

        CASE oc.category
          WHEN 'Other Revenue'          THEN v_other_rev     := v_other_rev     + v_cost_amount;
          WHEN 'Other Cost - Labor'     THEN v_oth_dir_lab   := v_oth_dir_lab   + v_cost_amount;
          WHEN 'Other Cost Non-Labor'   THEN v_oth_dir_nlab  := v_oth_dir_nlab  + v_cost_amount;
          ELSE NULL;
        END CASE;
      END LOOP;

      -- ---- [5] Revenue & Discount -------------------------------
      -- VOL_REV is a capacity/billing metric stored separately; it does not
      -- contribute to the P&L gross revenue for any model.
      v_gross_rev   := ROUND(v_labor_rev + v_fixed_rev + v_other_rev, 2);
      v_discount    := ROUND(v_gross_rev * NVL(v_adj_disc_pct, 0) / 100, 2);
      v_net_rev     := v_gross_rev - v_discount;

      -- ---- [6] Costs & margins ----------------------------------
      -- Fetch General Input % factors first — bases differ per Excel spec
      v_gi_found := FALSE;
      BEGIN
        SELECT * INTO v_gi
          FROM oc_est_general_input
         WHERE estimation_id = p_estimation_id AND year_index = v_yidx;
        v_gi_found := TRUE;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          -- Fall back to year 1 if this year_index has no row yet
          BEGIN
            SELECT * INTO v_gi
              FROM oc_est_general_input
             WHERE estimation_id = p_estimation_id AND year_index = LEAST(v_yidx, 1);
            v_gi_found := TRUE;
          EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
          END;
      END;

      IF v_gi_found THEN
        -- Travel / Contingency / Innovation: % of Resource Cost
        -- Commission / Mgmt OH / SGA: % of Net Revenue
        v_travel       := ROUND(v_res_cost * v_gi.travel_pct          / 100, 2);
        v_contingency  := ROUND(v_res_cost * v_gi.contingency_pct     / 100, 2);
        v_commission   := ROUND(v_net_rev  * v_gi.commissions_pct     / 100, 2);
        v_innovation   := ROUND(v_res_cost * v_gi.innovation_fund_pct / 100, 2);
        v_mgmt_oh      := ROUND(v_net_rev  * v_gi.mgmt_overheads_pct  / 100, 2);
        v_sga          := ROUND(v_net_rev  * v_gi.sga_costs_pct       / 100, 2);
      ELSE
        v_travel      := 0; v_contingency := 0; v_commission := 0;
        v_innovation  := 0; v_mgmt_oh     := 0; v_sga        := 0;
      END IF;

      -- Total Direct Cost = Resource Cost + Other Direct (Lab+NonLab) + Total Other Cost
      -- Total Other Cost = Travel + Contingency + Commission + Innovation
      v_total_direct := ROUND(v_res_cost + v_oth_dir_lab + v_oth_dir_nlab
                              + v_travel + v_contingency + v_commission + v_innovation, 2);
      v_direct_gm    := v_net_rev - v_total_direct;
      v_gross_margin := v_direct_gm - v_mgmt_oh;
      v_total_cost   := v_total_direct + v_mgmt_oh + v_sga;
      v_oper_margin  := v_gross_margin - v_sga;

      -- ---- [7] Write P&L row ------------------------------------
      INSERT INTO oc_est_pnl_monthly (
        estimation_id, period_year, period_month, month_index,
        headcount_total, billed_hrs, working_hrs,
        labor_revenue, volume_revenue, fixed_revenue, other_revenue_total,
        gross_revenue, discount, net_revenue,
        resource_cost, other_direct_labor, other_direct_non_labor, total_direct_cost,
        direct_gm, travel_cost, contingency_cost, commission_cost, innovation_cost,
        mgmt_overhead, gross_margin, sga_cost, total_cost, operating_margin,
        computed_by, computed_on
      ) VALUES (
        p_estimation_id, v_year, v_month, v_midx,
        v_hc_total, v_billed_hrs, v_working_hrs,
        v_labor_rev, v_vol_rev, v_fixed_rev, v_other_rev,
        v_gross_rev, v_discount, v_net_rev,
        v_res_cost, v_oth_dir_lab, v_oth_dir_nlab, v_total_direct,
        v_direct_gm, v_travel, v_contingency, v_commission, v_innovation,
        v_mgmt_oh, v_gross_margin, v_sga, v_total_cost, v_oper_margin,
        p_computed_by, SYSTIMESTAMP
      );

      v_cur := ADD_MONTHS(v_cur, 1);
    END LOOP;  -- period loop

  END compute_pnl;


  -- ================================================================
  -- save_estimation — recompute and stamp
  -- ================================================================
  PROCEDURE save_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2
  ) IS
  BEGIN
    guard_editable(p_estimation_id);
    compute_pnl(p_estimation_id, p_user);
    UPDATE oc_estimation
       SET updated_by = p_user, updated_on = SYSTIMESTAMP
     WHERE estimation_id = p_estimation_id;
    COMMIT;
  END save_estimation;


  -- ================================================================
  -- submit_estimation — Draft → PendingL1
  -- ================================================================
  PROCEDURE submit_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2
  ) IS
    v_status      oc_estimation.status%TYPE;
    v_model       oc_estimation.model%TYPE;
    v_latest      oc_estimation.is_latest%TYPE;
    v_adj_rev     NUMBER;
    v_gross_rev   NUMBER;
    v_rc_id       oc_estimation.rate_card_id%TYPE;
    v_est_start   oc_estimation.start_date%TYPE;
    v_est_end     oc_estimation.end_date%TYPE;
    v_bad_ms_name oc_rc_milestone.milestone_name%TYPE;
  BEGIN
    SELECT status, model, is_latest INTO v_status, v_model, v_latest
      FROM oc_estimation WHERE estimation_id = p_estimation_id;

    -- Only the latest version may be submitted for approval.
    IF v_latest = 'N' THEN
      RAISE_APPLICATION_ERROR(-20111,
        'Cannot submit: this is a superseded version. Only the latest version can be submitted.');
    END IF;

    IF v_status != 'Draft' THEN
      RAISE_APPLICATION_ERROR(-20102, 'Cannot submit: estimation is ' || v_status || ', not Draft.');
    END IF;

    compute_pnl(p_estimation_id, p_user);

    -- Spec 4.8 Billing Milestones Req 4: every Milestone Target Date must fall
    -- within this Estimation's own date range, else submission is blocked.
    -- Server-side mirror of the client-side check in main-rc-detail-page.js /
    -- firstSubmitValidationError so a direct API call cannot bypass it.
    IF v_model IN ('Capacity', 'Milestone') THEN
      SELECT rate_card_id, start_date, end_date
        INTO v_rc_id, v_est_start, v_est_end
        FROM oc_estimation WHERE estimation_id = p_estimation_id;

      IF v_rc_id IS NOT NULL AND v_est_start IS NOT NULL AND v_est_end IS NOT NULL THEN
        BEGIN
          SELECT milestone_name INTO v_bad_ms_name
            FROM oc_rc_milestone
           WHERE rate_card_id = v_rc_id
             AND (target_date < v_est_start OR target_date > v_est_end)
             AND ROWNUM = 1;

          RAISE_APPLICATION_ERROR(-20112,
            'Cannot submit: milestone "' || v_bad_ms_name || '" Target Date falls outside the Estimation dates (' ||
            TO_CHAR(v_est_start, 'YYYY-MM-DD') || ' to ' || TO_CHAR(v_est_end, 'YYYY-MM-DD') ||
            '). Adjust the milestone date on the Rate Card before submitting.');
        EXCEPTION WHEN NO_DATA_FOUND THEN
          NULL; -- all milestone dates are within range
        END;
      END IF;
    END IF;

    -- Volume submission gate: if adjusted revenue was set, gross revenue must match.
    IF v_model = 'Volume' THEN
      BEGIN
        SELECT adjusted_revenue
          INTO v_adj_rev
          FROM oc_est_adjust_revenue
         WHERE estimation_id = p_estimation_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        v_adj_rev := NULL;
      END;

      IF v_adj_rev IS NOT NULL THEN
        SELECT NVL(SUM(gross_revenue), 0)
          INTO v_gross_rev
          FROM oc_est_pnl_monthly
         WHERE estimation_id = p_estimation_id;

        -- 2.0 tolerance (not 0.01): the discount-% round-trip (target ->
        -- discountPct rounded to 3dp -> rates rounded to 4dp -> per-month/
        -- per-line revenue rounded to 2dp, summed across every RLS line and
        -- month) produces a few dollars of unavoidable float drift on larger
        -- estimations — 0.01 would flag that as a real mismatch when it isn't.
        IF ABS(v_gross_rev - v_adj_rev) > 2.0 THEN
          RAISE_APPLICATION_ERROR(-20110,
            'Volume revenue mismatch: gross revenue (' ||
            ROUND(v_gross_rev, 2) ||
            ') does not equal adjusted revenue (' ||
            ROUND(v_adj_rev, 2) ||
            '). Apply discount uniformly or adjust rates manually until they match before submitting.');
        END IF;
      END IF;
    END IF;

    UPDATE oc_estimation
       SET status       = 'PendingL1',
           submitted_by = p_user,
           submitted_on = SYSTIMESTAMP,
           updated_by   = p_user,
           updated_on   = SYSTIMESTAMP
     WHERE estimation_id = p_estimation_id;

    INSERT INTO oc_estimation_approval (estimation_id, action, prev_status, new_status, performed_by)
    VALUES (p_estimation_id, 'Submit', 'Draft', 'PendingL1', p_user);

    COMMIT;
  END submit_estimation;


  -- ================================================================
  -- approve_estimation — L1 or L2
  -- ================================================================
  PROCEDURE approve_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2,
    p_level         IN NUMBER   DEFAULT 1,
    p_comments      IN VARCHAR2 DEFAULT NULL
  ) IS
    v_est        oc_estimation%ROWTYPE;
    v_new_status VARCHAR2(20);
    v_action     VARCHAR2(20);
    v_new_ver    VARCHAR2(10);
    v_snapshot   CLOB;
  BEGIN
    SELECT * INTO v_est FROM oc_estimation WHERE estimation_id = p_estimation_id;

    IF p_level = 1 THEN
      IF v_est.status != 'PendingL1' THEN
        RAISE_APPLICATION_ERROR(-20103, 'Cannot L1-approve: status is ' || v_est.status);
      END IF;
      v_new_status := 'PendingL2'; v_action := 'ApproveL1';
      UPDATE oc_estimation
         SET status        = v_new_status,
             l1_approved_by = p_user,
             l1_approved_on = SYSTIMESTAMP,
             updated_by    = p_user, updated_on = SYSTIMESTAMP
       WHERE estimation_id = p_estimation_id;

    ELSIF p_level = 2 THEN
      IF v_est.status != 'PendingL2' THEN
        RAISE_APPLICATION_ERROR(-20104, 'Cannot L2-approve: status is ' || v_est.status);
      END IF;
      v_new_status := 'Approved'; v_action := 'ApproveL2';
      v_new_ver    := next_approved_ver(v_est.version_no);

      -- Recompute final P&L before approval
      compute_pnl(p_estimation_id, p_user);

      UPDATE oc_estimation
         SET status        = v_new_status,
             version_no    = v_new_ver,
             l2_approved_by = p_user,
             l2_approved_on = SYSTIMESTAMP,
             updated_by    = p_user, updated_on = SYSTIMESTAMP
       WHERE estimation_id = p_estimation_id;

      -- Write history snapshot (lightweight JSON)
      v_snapshot := '{"estimation_id":' || p_estimation_id ||
                    ',"estimation_number":"' || v_est.estimation_number || '"' ||
                    ',"version_no":"' || v_new_ver || '"' ||
                    ',"model":"' || v_est.model || '"' ||
                    ',"approved_by":"' || p_user || '"' ||
                    ',"approved_on":"' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || '"' ||
                    '}';
      INSERT INTO oc_estimation_history (estimation_id, version_no, snapshot_json, created_by)
      VALUES (p_estimation_id, v_new_ver, v_snapshot, p_user);

      -- Auto-approve the linked RC when it is still in Draft (created by
      -- the apply-discount flow to hold discounted rates for this estimation).
      DECLARE
        v_rc_id     NUMBER;
        v_rc_status VARCHAR2(20);
      BEGIN
        SELECT rate_card_id INTO v_rc_id
          FROM oc_estimation
         WHERE estimation_id = p_estimation_id;

        IF v_rc_id IS NOT NULL THEN
          SELECT status INTO v_rc_status
            FROM oc_rate_card
           WHERE rate_card_id = v_rc_id;

          IF v_rc_status = 'Draft' THEN
            UPDATE oc_rate_card
               SET status         = 'Approved',
                   -- Backfill L1 so a card jumped straight Draft->Approved is
                   -- not left half-signed (only stamp if not already set).
                   l1_approved_by = NVL(l1_approved_by, p_user),
                   l1_approved_on = NVL(l1_approved_on, SYSTIMESTAMP),
                   l2_approved_by = p_user,
                   l2_approved_on = SYSTIMESTAMP,
                   updated_by     = p_user,
                   updated_on     = SYSTIMESTAMP
             WHERE rate_card_id   = v_rc_id;

            -- 'ApproveL2' is the valid chk_oc_rca_action value for a final
            -- approval. 'AutoApproved' is not in the constraint's allowed set
            -- and raises ORA-02290, rolling back the whole L2 approval.
            INSERT INTO oc_rate_card_approval (
              rate_card_id, action, prev_status, new_status, performed_by, comments)
            VALUES (v_rc_id, 'ApproveL2', 'Draft', 'Approved', p_user,
                    'Auto-approved with estimation ' || v_est.estimation_number);
          END IF;
        END IF;
      EXCEPTION WHEN NO_DATA_FOUND THEN NULL; -- estimation has no RC — skip
      END;

    ELSE
      RAISE_APPLICATION_ERROR(-20105, 'Invalid approval level: ' || p_level || '. Must be 1 or 2.');
    END IF;

    INSERT INTO oc_estimation_approval
      (estimation_id, action, prev_status, new_status, performed_by, comments)
    VALUES (p_estimation_id, v_action, v_est.status, v_new_status, p_user, p_comments);

    COMMIT;
  END approve_estimation;


  -- ================================================================
  -- reject_estimation
  -- ================================================================
  PROCEDURE reject_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2,
    p_reason        IN VARCHAR2
  ) IS
    v_status oc_estimation.status%TYPE;
  BEGIN
    SELECT status INTO v_status FROM oc_estimation WHERE estimation_id = p_estimation_id;
    IF v_status NOT IN ('PendingL1','PendingL2') THEN
      RAISE_APPLICATION_ERROR(-20106, 'Cannot reject: estimation is ' || v_status);
    END IF;

    UPDATE oc_estimation
       SET status          = 'Rejected',
           rejection_reason = p_reason,
           updated_by      = p_user,
           updated_on      = SYSTIMESTAMP
     WHERE estimation_id = p_estimation_id;

    INSERT INTO oc_estimation_approval
      (estimation_id, action, prev_status, new_status, performed_by, comments)
    VALUES (p_estimation_id, 'Reject', v_status, 'Rejected', p_user, p_reason);

    COMMIT;
  END reject_estimation;


  -- ================================================================
  -- cancel_estimation
  -- ================================================================
  PROCEDURE cancel_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2,
    p_reason        IN VARCHAR2 DEFAULT NULL
  ) IS
    v_status oc_estimation.status%TYPE;
  BEGIN
    SELECT status INTO v_status FROM oc_estimation WHERE estimation_id = p_estimation_id;
    IF v_status IN ('Approved','Cancelled') THEN
      RAISE_APPLICATION_ERROR(-20107, 'Cannot cancel: estimation is ' || v_status);
    END IF;

    UPDATE oc_estimation
       SET status       = 'Cancelled',
           cancelled_by = p_user,
           cancelled_on = SYSTIMESTAMP,
           updated_by   = p_user,
           updated_on   = SYSTIMESTAMP
     WHERE estimation_id = p_estimation_id;

    INSERT INTO oc_estimation_approval
      (estimation_id, action, prev_status, new_status, performed_by, comments)
    VALUES (p_estimation_id, 'Cancel', v_status, 'Cancelled', p_user, p_reason);

    COMMIT;
  END cancel_estimation;


  -- ================================================================
  -- copy_estimation — clone to new Draft version
  -- ================================================================
  FUNCTION copy_estimation(
    p_estimation_id IN NUMBER,
    p_user          IN VARCHAR2,
    p_new_model     IN VARCHAR2 DEFAULT NULL
  ) RETURN NUMBER IS
    v_src        oc_estimation%ROWTYPE;
    v_new_id     NUMBER;
    v_new_ver    VARCHAR2(10);
    v_model      oc_estimation.model%TYPE;

    -- ID maps: old child id → new child id
    TYPE t_id_map IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    v_rls_map    t_id_map;
    v_oc_map     t_id_map;
    v_vol_map    t_id_map;
    v_gic_map    t_id_map;   -- gi_country_id map

    v_new_line_id  NUMBER;
    v_old_id       PLS_INTEGER;

  BEGIN
    SELECT * INTO v_src FROM oc_estimation WHERE estimation_id = p_estimation_id;
    v_new_ver := next_draft_ver(v_src.version_no);

    -- Effective revenue model for the copy. Changing it is allowed only when no
    -- contract is tied to the source estimation.
    v_model := NVL(p_new_model, v_src.model);
    IF v_model != v_src.model AND v_src.contract_number IS NOT NULL THEN
      RAISE_APPLICATION_ERROR(-20112,
        'Revenue model cannot be changed: a contract (' || v_src.contract_number ||
        ') is already tied to this estimation.');
    END IF;

    -- ---- Copy header ------------------------------------------
    -- When the model changes, drop the linked rate card (it is model-specific and
    -- must be re-linked to a rate card of the new model).
    -- Carry the source estimation_number forward: all versions of one estimation
    -- share the same human-facing number (EST-YYYY-NNNNNN); only version_no differs.
    -- Passing it explicitly stops trg_oc_est_number from minting a new number.
    INSERT INTO oc_estimation (
      estimation_number,
      estimation_name, client_id, opportunity_name, opportunity_id,
      contract_number, project_id, model, currency_code, rate_card_id,
      start_date, end_date, transition_end_date,
      version_no, is_latest, parent_estimation_id, status,
      notes, created_by
    ) VALUES (
      v_src.estimation_number,
      v_src.estimation_name, v_src.client_id, v_src.opportunity_name, v_src.opportunity_id,
      v_src.contract_number, v_src.project_id, v_model, v_src.currency_code,
      CASE WHEN v_model != v_src.model THEN NULL ELSE v_src.rate_card_id END,
      v_src.start_date, v_src.end_date, v_src.transition_end_date,
      v_new_ver, 'Y', p_estimation_id, 'Draft',
      v_src.notes, p_user
    ) RETURNING estimation_id INTO v_new_id;

    -- Lock source
    UPDATE oc_estimation
       SET is_latest = 'N', updated_by = p_user, updated_on = SYSTIMESTAMP
     WHERE estimation_id = p_estimation_id;

    -- Log copy action on source
    INSERT INTO oc_estimation_approval
      (estimation_id, action, prev_status, new_status, performed_by,
       comments)
    VALUES (p_estimation_id, 'Copy', v_src.status, v_src.status, p_user,
            'Copied to new estimation ' || v_new_id || ' (' || v_new_ver || ')');

    -- ---- Copy RLS lines ---------------------------------------
    FOR src IN (SELECT * FROM oc_est_rls_line
                 WHERE estimation_id = p_estimation_id ORDER BY line_no) LOOP
      -- Copy every data column. role_name is NOT NULL, and grade/description/
      -- client_role_name/city/base_bill_rate_per_hr were added to the table by
      -- later features — omitting any of them either violates NOT NULL
      -- (ORA-01400 on role_name) or silently drops data on the copy.
      INSERT INTO oc_est_rls_line (
        estimation_id, line_no, role_id, role_name, grade, description,
        client_role_id, client_role_name, resource_type,
        client_interview, billing_status, country_id, city,
        resource_count, allocation_pct, billable_hrs_per_day, utilization_pct,
        bill_rate_per_hr, base_bill_rate_per_hr,
        corp_rate_per_hr, cost_rate_per_hr, contractor_cost_per_hr,
        eff_start_date, transition_end_date, eff_end_date,
        rc_labor_line_id, is_active, created_by
      ) VALUES (
        v_new_id, src.line_no, src.role_id, src.role_name, src.grade, src.description,
        src.client_role_id, src.client_role_name, src.resource_type,
        src.client_interview, src.billing_status, src.country_id, src.city,
        src.resource_count, src.allocation_pct, src.billable_hrs_per_day, src.utilization_pct,
        src.bill_rate_per_hr, src.base_bill_rate_per_hr,
        src.corp_rate_per_hr, src.cost_rate_per_hr, src.contractor_cost_per_hr,
        src.eff_start_date, src.transition_end_date, src.eff_end_date,
        src.rc_labor_line_id, src.is_active, p_user
      ) RETURNING line_id INTO v_new_line_id;
      v_rls_map(src.line_id) := v_new_line_id;
    END LOOP;

    -- Copy RLS monthly
    v_old_id := v_rls_map.FIRST;
    WHILE v_old_id IS NOT NULL LOOP
      INSERT INTO oc_est_rls_monthly (line_id, period_year, period_month, month_index,
                                      headcount, is_override, created_by)
      SELECT v_rls_map(v_old_id), period_year, period_month, month_index,
             headcount, is_override, p_user
        FROM oc_est_rls_monthly WHERE line_id = v_old_id;
      v_old_id := v_rls_map.NEXT(v_old_id);
    END LOOP;

    -- ---- Copy Other Cost lines --------------------------------
    FOR src IN (SELECT * FROM oc_est_other_cost
                 WHERE estimation_id = p_estimation_id ORDER BY line_no) LOOP
      INSERT INTO oc_est_other_cost (
        estimation_id, line_no, category, cost_type_id,
        vendor_name, description, is_active, created_by
      ) VALUES (
        v_new_id, src.line_no, src.category, src.cost_type_id,
        src.vendor_name, src.description, src.is_active, p_user
      ) RETURNING cost_id INTO v_new_line_id;
      v_oc_map(src.cost_id) := v_new_line_id;
    END LOOP;

    -- Copy Other Cost monthly
    v_old_id := v_oc_map.FIRST;
    WHILE v_old_id IS NOT NULL LOOP
      INSERT INTO oc_est_other_cost_monthly (cost_id, period_year, period_month,
                                             month_index, amount, created_by)
      SELECT v_oc_map(v_old_id), period_year, period_month, month_index, amount, p_user
        FROM oc_est_other_cost_monthly WHERE cost_id = v_old_id;
      v_old_id := v_oc_map.NEXT(v_old_id);
    END LOOP;

    -- ---- Copy Volume lines (Volume model only) ----------------
    -- Keyed off the effective (possibly changed) model, and only when the source
    -- was Volume too — a model change away from Volume drops these lines.
    IF v_model = 'Volume' AND v_src.model = 'Volume' THEN
      FOR src IN (SELECT * FROM oc_est_vol_line
                   WHERE estimation_id = p_estimation_id ORDER BY line_no) LOOP
        INSERT INTO oc_est_vol_line (
          estimation_id, line_no, item_id, unit_id,
          rate_card_line_id, is_active, created_by
        ) VALUES (
          v_new_id, src.line_no, src.item_id, src.unit_id,
          src.rate_card_line_id, src.is_active, p_user
        ) RETURNING line_id INTO v_new_line_id;
        v_vol_map(src.line_id) := v_new_line_id;
      END LOOP;

      v_old_id := v_vol_map.FIRST;
      WHILE v_old_id IS NOT NULL LOOP
        INSERT INTO oc_est_vol_monthly (line_id, period_year, period_month, month_index,
                                        est_volume, est_revenue, created_by)
        SELECT v_vol_map(v_old_id), period_year, period_month, month_index,
               est_volume, NULL, p_user  -- reset computed revenue
          FROM oc_est_vol_monthly WHERE line_id = v_old_id;
        v_old_id := v_vol_map.NEXT(v_old_id);
      END LOOP;
    END IF;

    -- ---- Copy General Inputs ----------------------------------
    INSERT INTO oc_est_general_input (
      estimation_id, year_index, travel_pct, contingency_pct, commissions_pct,
      innovation_fund_pct, mgmt_overheads_pct, sga_costs_pct, created_by
    )
    SELECT v_new_id, year_index, travel_pct, contingency_pct, commissions_pct,
           innovation_fund_pct, mgmt_overheads_pct, sga_costs_pct, p_user
      FROM oc_est_general_input WHERE estimation_id = p_estimation_id;

    -- Copy GI Country + COLA
    FOR src IN (SELECT * FROM oc_est_gi_country WHERE estimation_id = p_estimation_id) LOOP
      INSERT INTO oc_est_gi_country (estimation_id, country_id, created_by)
      VALUES (v_new_id, src.country_id, p_user)
      RETURNING gi_country_id INTO v_new_line_id;
      v_gic_map(src.gi_country_id) := v_new_line_id;
    END LOOP;

    v_old_id := v_gic_map.FIRST;
    WHILE v_old_id IS NOT NULL LOOP
      INSERT INTO oc_est_gi_country_cola (
        gi_country_id, year_index, contractor_cola_pct, annual_rate_discount_pct, created_by
      )
      SELECT v_gic_map(v_old_id), year_index, contractor_cola_pct, annual_rate_discount_pct, p_user
        FROM oc_est_gi_country_cola WHERE gi_country_id = v_old_id;
      v_old_id := v_gic_map.NEXT(v_old_id);
    END LOOP;

    -- Copy Revenue Adjustment (if any)
    INSERT INTO oc_est_adjust_revenue (estimation_id, adjusted_revenue, discount_pct,
                                       apply_uniformly, updated_by)
    SELECT v_new_id, adjusted_revenue, discount_pct, apply_uniformly, p_user
      FROM oc_est_adjust_revenue WHERE estimation_id = p_estimation_id;

    COMMIT;
    RETURN v_new_id;
  END copy_estimation;

END pkg_oc_estimation;
/
SHOW ERRORS

PROMPT >> models/estimation/08_pkg_estimation.sql complete.
PROMPT >> Package: PKG_OC_ESTIMATION
PROMPT >> Procedures: compute_pnl, save_estimation, submit_estimation,
PROMPT >>             approve_estimation, reject_estimation, cancel_estimation
PROMPT >> Functions:  compute_vol_rev, copy_estimation
