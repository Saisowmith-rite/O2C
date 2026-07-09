-- ================================================================
-- APPLY UNIFORM DISCOUNT v2  POST /oc/estimations/:id/apply-discount
-- ================================================================
-- Replaces: 09_ords_est_apply_discount.sql
-- Body: { "discountPct": 10.0, "adjustedRevenue": 54000, "user": "..." }
--
-- Single-pass discount application.  For Volume model, rates are
-- reduced in the Rate Card (vol lines, slabs, tiers, labour lines)
-- and the RC is versioned according to its current status:
--
--   RC = Draft        → apply discount directly to existing RC
--   RC = PendingL1/L2 → clone RC to new Draft (version+1),
--                        set old RC → Superseded,
--                        re-link estimation + est vol lines to new RC
--   RC = Approved     → clone RC to new Draft (version+1),
--                        old RC stays Approved (historical record),
--                        re-link estimation + est vol lines to new RC
--
-- Steps for ALL models:
--   1. RC versioning   (Volume only, based on RC status above)
--   2. Vol line rates  (Volume only): rate, fixed_amount,
--                      arc_unit_rate, rrc_unit_rate, slab_rate,
--                      tier_unit_rate, tier_amount
--   3. RC Labour Lines (all models): uom_bill_rate, bill_rate_per_hour
--   4. RLS Bill Rates  (all models): bill_rate_per_hr
--   5. RC Milestones   (Capacity/Milestone): fixed_amount + RC header
--   6. Adjust Revenue  (all): discount_pct=0 so compute_pnl won't
--                      double-deduct the baked-in discount
--   7. PNL Recompute   (all): pkg_oc_estimation.save_estimation
--
-- Response:
--   { "status":"applied", "rlsRows":N, "labourLineRows":N,
--     "milestoneRows":N, "volLineRows":N,
--     "newRcId": N|null, "newRcVersion": N|null }
--
-- Safe to re-run: DEFINE_HANDLER replaces existing handler.
-- Depends on: 10_ddl_rc_superseded_status.sql
-- ================================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.estimation',
    p_pattern     => ':id/apply-discount');

  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/apply-discount',
    p_method        => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source        => q'~
DECLARE
  l_body         CLOB          := :body_text;
  l_user         VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_disc_pct     NUMBER        := NVL(TO_NUMBER(JSON_VALUE(l_body,'$.discountPct')),0);
  l_adj_rev      NUMBER        := TO_NUMBER(JSON_VALUE(l_body,'$.adjustedRevenue'));
  l_factor       NUMBER;

  /* estimation info */
  l_rc_id        NUMBER;
  l_model        VARCHAR2(50);

  /* RC versioning */
  l_rc_status    VARCHAR2(20);
  l_rc_ver       NUMBER;
  l_new_rc_id    NUMBER  := NULL;   -- populated when new RC version is created
  l_new_rc_ver   NUMBER  := NULL;

  /* counters */
  l_rls_rows     NUMBER := 0;
  l_lab_rows     NUMBER := 0;
  l_mil_rows     NUMBER := 0;
  l_vol_rows     NUMBER := 0;
  l_mil_total    NUMBER := 0;
BEGIN
  /* ── Version lock: reject edits to a superseded / non-editable version ── */
  pkg_oc_estimation.assert_editable(:id);

  /* ── Input validation ─────────────────────────────────────── */
  IF l_disc_pct < 0 OR l_disc_pct >= 100 THEN
    :status_code := 400;
    HTP.P('{"error":"discountPct must be between 0 and 99.999"}');
    RETURN;
  END IF;

  l_factor := 1 - (l_disc_pct / 100);

  /* ── Fetch estimation model + linked RC ───────────────────── */
  SELECT rate_card_id, model
    INTO l_rc_id, l_model
    FROM oc_estimation
   WHERE estimation_id = :id;

  /* ── [1] RC VERSIONING (Volume model only) ────────────────── */
  IF l_model = 'Volume' AND l_rc_id IS NOT NULL THEN

    SELECT status, NVL(version_no, 1)
      INTO l_rc_status, l_rc_ver
      FROM oc_rate_card
     WHERE rate_card_id = l_rc_id;

    IF l_rc_status IN ('PendingL1','PendingL2','Approved') THEN
      /* ── Clone RC header ────────────────────────────────────── */
      DECLARE
        l_src oc_rate_card%ROWTYPE;
      BEGIN
        SELECT * INTO l_src FROM oc_rate_card WHERE rate_card_id = l_rc_id;

        INSERT INTO oc_rate_card (
          client_id, opportunity_name, opportunity_id,
          currency_code, contract_number, status, version_no,
          revenue_model, uom, estimated_revenue,
          effective_start_date, effective_end_date,
          contract_start_date, contract_end_date,
          created_by, created_on)
        VALUES (
          l_src.client_id, l_src.opportunity_name, l_src.opportunity_id,
          l_src.currency_code, l_src.contract_number,
          'Draft', l_rc_ver + 1,
          l_src.revenue_model, l_src.uom, l_src.estimated_revenue,
          l_src.effective_start_date, l_src.effective_end_date,
          l_src.contract_start_date, l_src.contract_end_date,
          l_user, SYSTIMESTAMP)
        RETURNING rate_card_id INTO l_new_rc_id;

        l_new_rc_ver := l_rc_ver + 1;
      END;

      /* ── Clone Vol lines (header only — rates cloned before discount) */
      INSERT INTO oc_rc_vol_line (
        rate_card_id, line_no, item_id, unit_id,
        rate_type, rate, fixed_amount,
        mbg_applicable, mbg_amount,
        deadband_applicable, deadband_type,
        baseline_volume, upside_pct, downside_pct,
        arc_unit_rate, rrc_unit_rate,
        revenue_calc_from, quarterly_adhoc,
        effective_start_date, effective_end_date,
        location, created_by, created_on)
      SELECT l_new_rc_id, line_no, item_id, unit_id,
             rate_type, rate, fixed_amount,
             mbg_applicable, mbg_amount,
             deadband_applicable, deadband_type,
             baseline_volume, upside_pct, downside_pct,
             arc_unit_rate, rrc_unit_rate,
             revenue_calc_from, quarterly_adhoc,
             effective_start_date, effective_end_date,
             location, l_user, SYSTIMESTAMP
        FROM oc_rc_vol_line
       WHERE rate_card_id = l_rc_id;

      /* ── Clone Vol slabs (mapped to new line_ids via line_no) ── */
      INSERT INTO oc_rc_vol_slab (
        line_id, slab_no, volume_from, volume_to, slab_rate,
        created_by, created_on)
      SELECT nl.line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate,
             l_user, SYSTIMESTAMP
        FROM oc_rc_vol_line  ol
        JOIN oc_rc_vol_line  nl ON nl.rate_card_id = l_new_rc_id
                                AND nl.line_no      = ol.line_no
        JOIN oc_rc_vol_slab  s  ON s.line_id        = ol.line_id
       WHERE ol.rate_card_id = l_rc_id;

      /* ── Clone Vol tiers ────────────────────────────────────── */
      INSERT INTO oc_rc_vol_tier (
        line_id, direction, tier_no, tier_label,
        unit_rate_change_pct, tier_unit_rate, tier_amount,
        volume_from, volume_to, created_by, created_on)
      SELECT nl.line_id, t.direction, t.tier_no, t.tier_label,
             t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
             t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
        FROM oc_rc_vol_line  ol
        JOIN oc_rc_vol_line  nl ON nl.rate_card_id = l_new_rc_id
                                AND nl.line_no      = ol.line_no
        JOIN oc_rc_vol_tier  t  ON t.line_id        = ol.line_id
       WHERE ol.rate_card_id = l_rc_id;

      /* ── Clone Vol line locations ────────────────────────────── */
      BEGIN
        INSERT INTO oc_rc_vol_line_location (line_id, country_id, created_by, created_on)
        SELECT nl.line_id, loc.country_id, l_user, SYSTIMESTAMP
          FROM oc_rc_vol_line          ol
          JOIN oc_rc_vol_line          nl  ON nl.rate_card_id = l_new_rc_id
                                          AND nl.line_no      = ol.line_no
          JOIN oc_rc_vol_line_location loc ON loc.line_id     = ol.line_id
         WHERE ol.rate_card_id = l_rc_id;
      EXCEPTION WHEN OTHERS THEN NULL; -- table may not exist in all envs
      END;

      /* ── Clone Labour lines ─────────────────────────────────── */
      INSERT INTO oc_rc_labor_line (
        rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
        country, uom, uom_bill_rate, bill_rate_per_hour,
        effective_start_date, effective_end_date, created_by, created_on)
      SELECT l_new_rc_id, line_no, role_catalogue_id, role_name, band_grade,
             country, uom, uom_bill_rate, bill_rate_per_hour,
             effective_start_date, effective_end_date, l_user, SYSTIMESTAMP
        FROM oc_rc_labor_line
       WHERE rate_card_id = l_rc_id;

      /* ── Mark old RC Superseded (only when it was pending approval) */
      IF l_rc_status IN ('PendingL1','PendingL2') THEN
        UPDATE oc_rate_card
           SET status         = 'Superseded',
               superseded_by  = l_new_rc_id,
               updated_by     = l_user,
               updated_on     = SYSTIMESTAMP
         WHERE rate_card_id   = l_rc_id;

        INSERT INTO oc_rate_card_approval (
          rate_card_id, action, prev_status, new_status, performed_by, comments)
        VALUES (l_rc_id, 'Cancel', l_rc_status, 'Superseded', l_user,
                'Superseded by RC version ' || l_new_rc_ver ||
                ' (estimation discount applied)');
      END IF;
      -- Approved RC: no status change — historical record is preserved.

      /* ── Audit log for new RC ───────────────────────────────── */
      INSERT INTO oc_rate_card_approval (
        rate_card_id, action, prev_status, new_status, performed_by, comments)
      VALUES (l_new_rc_id, 'Copy', NULL, 'Draft', l_user,
              'New version v' || l_new_rc_ver ||
              ' created for estimation discount. Source RC=' || l_rc_id);

      /* ── Re-link estimation to new RC ───────────────────────── */
      UPDATE oc_estimation
         SET rate_card_id = l_new_rc_id,
             updated_by   = l_user,
             updated_on   = SYSTIMESTAMP
       WHERE estimation_id = :id;

      /* ── Re-link OC_EST_VOL_LINE → new RC vol line IDs ─────── */
      UPDATE oc_est_vol_line evl
         SET rate_card_line_id = (
               SELECT nl.line_id
                 FROM oc_rc_vol_line nl
                WHERE nl.rate_card_id = l_new_rc_id
                  AND nl.line_no = (
                        SELECT ol.line_no
                          FROM oc_rc_vol_line ol
                         WHERE ol.line_id = evl.rate_card_line_id)),
             updated_by       = l_user,
             updated_on       = SYSTIMESTAMP
       WHERE evl.estimation_id = :id;

      /* Work on the new RC going forward */
      l_rc_id := l_new_rc_id;
    END IF; -- RC status branch
  END IF; -- Volume model versioning

  /* ── [2] VOL LINE RATES (Volume model only) ───────────────── */
  IF l_model = 'Volume' AND l_rc_id IS NOT NULL THEN

    /* Reduce primary rate columns on vol lines */
    UPDATE oc_rc_vol_line
       SET rate          = CASE WHEN NVL(rate,0)          > 0 THEN ROUND(rate          * l_factor, 4) ELSE rate          END,
           fixed_amount  = CASE WHEN NVL(fixed_amount,0)  > 0 THEN ROUND(fixed_amount  * l_factor, 2) ELSE fixed_amount  END,
           arc_unit_rate = CASE WHEN NVL(arc_unit_rate,0) > 0 THEN ROUND(arc_unit_rate * l_factor, 4) ELSE arc_unit_rate END,
           rrc_unit_rate = CASE WHEN NVL(rrc_unit_rate,0) > 0 THEN ROUND(rrc_unit_rate * l_factor, 4) ELSE rrc_unit_rate END,
           updated_by    = l_user,
           updated_on    = SYSTIMESTAMP
     WHERE rate_card_id  = l_rc_id;

    l_vol_rows := SQL%ROWCOUNT;

    /* Reduce slab rates */
    UPDATE oc_rc_vol_slab s
       SET s.slab_rate  = CASE WHEN NVL(s.slab_rate,0) > 0 THEN ROUND(s.slab_rate * l_factor, 4) ELSE s.slab_rate END,
           s.updated_by = l_user,
           s.updated_on = SYSTIMESTAMP
     WHERE s.line_id IN (SELECT line_id FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id);

    /* Reduce tier rates */
    UPDATE oc_rc_vol_tier t
       SET t.tier_unit_rate = CASE WHEN NVL(t.tier_unit_rate,0) > 0 THEN ROUND(t.tier_unit_rate * l_factor, 4) ELSE t.tier_unit_rate END,
           t.tier_amount    = CASE WHEN NVL(t.tier_amount,0)    > 0 THEN ROUND(t.tier_amount    * l_factor, 2) ELSE t.tier_amount    END,
           t.updated_by     = l_user,
           t.updated_on     = SYSTIMESTAMP
     WHERE t.line_id IN (SELECT line_id FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id);

  END IF;

  /* ── [3] RC LABOUR LINES (all models) ────────────────────── */
  IF l_rc_id IS NOT NULL THEN
    UPDATE oc_rc_labor_line
       SET uom_bill_rate      = ROUND(uom_bill_rate * l_factor, 4),
           bill_rate_per_hour = CASE
                                  WHEN NVL(bill_rate_per_hour,0) > 0
                                  THEN ROUND(bill_rate_per_hour * l_factor, 4)
                                  ELSE bill_rate_per_hour
                                END,
           updated_by         = l_user,
           updated_on         = SYSTIMESTAMP
     WHERE rate_card_id       = l_rc_id
       AND uom_bill_rate       > 0;
    l_lab_rows := SQL%ROWCOUNT;
  END IF;

  /* ── [4] RLS BILL RATES (all models) ─────────────────────── */
  UPDATE oc_est_rls_line
     SET bill_rate_per_hr = CASE
                              WHEN NVL(bill_rate_per_hr,0) > 0
                              THEN ROUND(bill_rate_per_hr * l_factor, 4)
                              ELSE bill_rate_per_hr
                            END,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP
   WHERE estimation_id    = :id
     AND is_active        = 'Y'
     AND NVL(bill_rate_per_hr,0) > 0;
  l_rls_rows := SQL%ROWCOUNT;

  /* ── [5] RC MILESTONES (Capacity / Milestone only) ────────── */
  IF l_rc_id IS NOT NULL AND l_model IN ('Capacity','Milestone') THEN
    UPDATE oc_rc_milestone
       SET fixed_amount  = ROUND(fixed_amount * l_factor, 2),
           updated_by    = l_user,
           updated_on    = SYSTIMESTAMP
     WHERE rate_card_id  = l_rc_id
       AND accrual_status NOT IN ('Cancelled')
       AND fixed_amount   > 0;
    l_mil_rows := SQL%ROWCOUNT;

    SELECT NVL(SUM(fixed_amount), 0)
      INTO l_mil_total
      FROM oc_rc_milestone
     WHERE rate_card_id   = l_rc_id
       AND accrual_status NOT IN ('Cancelled');

    UPDATE oc_rate_card
       SET estimated_revenue = l_mil_total,
           updated_by        = l_user,
           updated_on        = SYSTIMESTAMP
     WHERE rate_card_id      = l_rc_id;
  END IF;

  /* ── [6] RECORD ADJUSTED REVENUE ─────────────────────────── */
  -- discount_pct = 0: discount is baked into rates;
  -- compute_pnl must not apply a second deduction.
  MERGE INTO oc_est_adjust_revenue dest
  USING (SELECT :id AS estimation_id FROM DUAL) src
  ON (dest.estimation_id = src.estimation_id)
  WHEN MATCHED THEN UPDATE SET
    adjusted_revenue = l_adj_rev,
    discount_pct     = 0,
    apply_uniformly  = 'Y',
    updated_by       = l_user,
    updated_on       = SYSTIMESTAMP
  WHEN NOT MATCHED THEN INSERT (
    estimation_id, adjusted_revenue, discount_pct, apply_uniformly,
    updated_by, updated_on)
  VALUES (
    :id, l_adj_rev, 0, 'Y', l_user, SYSTIMESTAMP);

  /* ── [7] RECOMPUTE PNL ────────────────────────────────────── */
  pkg_oc_estimation.save_estimation(p_estimation_id => :id, p_user => l_user);

  COMMIT;

  HTP.P('{"status":"applied"'                     ||
        ',"rlsRows":'        || l_rls_rows         ||
        ',"labourLineRows":' || l_lab_rows          ||
        ',"milestoneRows":'  || l_mil_rows          ||
        ',"volLineRows":'    || l_vol_rows          ||
        ',"newRcId":'        || NVL(TO_CHAR(l_new_rc_id), 'null')  ||
        ',"newRcVersion":'   || NVL(TO_CHAR(l_new_rc_ver), 'null') ||
        '}');

EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/
