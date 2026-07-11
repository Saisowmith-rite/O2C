--==============================================================
-- scripts/migrations/21_cascade_opp_name.sql
-- Cascade opportunity_name from oc_rate_card to oc_estimation
--
-- Step 1: Backfill existing mismatches
-- Step 2: Redeploy updateRateCard handler with cascade logic
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT -- Step 1: Backfill opportunity_name on estimations where it drifted
BEGIN
  UPDATE oc_estimation e
     SET e.opportunity_name = (
           SELECT rc.opportunity_name
             FROM oc_rate_card rc
            WHERE rc.rate_card_id = e.rate_card_id),
         e.updated_on = SYSTIMESTAMP
   WHERE e.rate_card_id IS NOT NULL
     AND e.opportunity_name != (
           SELECT rc.opportunity_name
             FROM oc_rate_card rc
            WHERE rc.rate_card_id = e.rate_card_id);
  DBMS_OUTPUT.PUT_LINE('  Backfilled ' || SQL%ROWCOUNT || ' estimation(s).');
  COMMIT;
END;
/

PROMPT -- Step 2: Redeploy updateRateCard handler with cascade to oc_estimation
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
                 'itemName' VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id=vl.item_id),
                 'unitId' VALUE vl.unit_id,
                 'unitName' VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id=vl.unit_id),
                 'rateType' VALUE vl.rate_type,'rate' VALUE vl.rate,
                 'fixedAmount' VALUE vl.fixed_amount,
                 'mbgApplicable' VALUE vl.mbg_applicable,'mbgAmount' VALUE vl.mbg_amount,
                 'deadbandApplicable' VALUE vl.deadband_applicable,
                 'deadbandType' VALUE vl.deadband_type,
                 'baselineVolume' VALUE vl.baseline_volume,'upsidePct' VALUE vl.upside_pct,
                 'downsidePct' VALUE vl.downside_pct,'arcUnitRate' VALUE vl.arc_unit_rate,
                 'rrcUnitRate' VALUE vl.rrc_unit_rate,'revenueCalcFrom' VALUE vl.revenue_calc_from,
                 'quarterlyAdhoc' VALUE vl.quarterly_adhoc,
                 'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date,'YYYY-MM-DD'),
                 'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,  'YYYY-MM-DD')
                 RETURNING CLOB) ORDER BY vl.line_no RETURNING CLOB)
      INTO l_lines_json FROM oc_rc_vol_line vl WHERE vl.rate_card_id = l_rc_id;
    ELSIF l_model = 'Labor / T&M' THEN
      SELECT JSON_ARRAYAGG(
               JSON_OBJECT('lineNo' VALUE ll.line_no,
                 'roleCatalogueId' VALUE ll.role_catalogue_id,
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
             'clientName' VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),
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
         effective_end_date   = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
         contract_start_date  = CASE WHEN JSON_VALUE(l_body,'$.contractStartDate')  IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractStartDate'), 1,10),'YYYY-MM-DD') END,
         contract_end_date    = CASE WHEN JSON_VALUE(l_body,'$.contractEndDate')    IS NULL THEN NULL
                                     ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractEndDate'),   1,10),'YYYY-MM-DD') END,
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

  -- Cascade opportunity name to all estimations linked to this RC
  IF JSON_VALUE(l_body,'$.opportunityName') IS NOT NULL THEN
    UPDATE oc_estimation
       SET opportunity_name = JSON_VALUE(l_body,'$.opportunityName'),
           updated_on       = SYSTIMESTAMP
     WHERE rate_card_id = l_rc_id;
  END IF;

  l_new_model := NVL(JSON_VALUE(l_body,'$.revenueModel'), l_model);

  DELETE FROM oc_rc_vol_line WHERE rate_card_id = l_rc_id;
  -- Labor lines have an FK (FK_OC_ERLS_LABOR_LINE, oc_est_rls_line) and are
  -- handled via UPSERT in the 'Labor / T&M' branch below — never
  -- blanket-deleted here (would raise ORA-02292 whenever an estimation
  -- still references the line).
  DELETE FROM oc_rc_milestone  WHERE rate_card_id = l_rc_id;

  IF l_new_model = 'Volume' THEN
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
      INSERT INTO oc_rc_vol_line (
        rate_card_id, line_no, item_id, unit_id,
        rate_type, rate, fixed_amount,
        mbg_applicable, mbg_amount,
        deadband_applicable, deadband_type,
        baseline_volume, upside_pct, downside_pct,
        arc_unit_rate, rrc_unit_rate,
        revenue_calc_from, quarterly_adhoc,
        effective_start_date, effective_end_date,
        created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.item_id, ln.unit_id,
              ln.rate_type, ln.rate, ln.fixed_amount,
              NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
              NVL(ln.deadband_applicable,'No'), ln.deadband_type,
              ln.baseline_volume, ln.upside_pct, ln.downside_pct,
              ln.arc_unit_rate, ln.rrc_unit_rate,
              ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'),
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              l_user, SYSTIMESTAMP)
      RETURNING line_id INTO l_line_id;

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

  ELSIF l_new_model = 'Labor / T&M' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no            NUMBER        PATH '$.lineNo',
        role_catalogue_id  NUMBER        PATH '$.roleCatalogueId',
        role_name          VARCHAR2(200) PATH '$.roleName',
        band_grade         VARCHAR2(100) PATH '$.bandGrade',
        country            VARCHAR2(50)  PATH '$.country',
        uom                VARCHAR2(30)  PATH '$.uom',
        uom_bill_rate      NUMBER        PATH '$.uomBillRate',
        eff_start_str      VARCHAR2(50)  PATH '$.effectiveStartDate',
        eff_end_str        VARCHAR2(50)  PATH '$.effectiveEndDate'))
    ) LOOP
      l_bph := NULL; l_hours := NULL;
      IF ln.uom_bill_rate IS NOT NULL THEN
        IF    LOWER(ln.uom) = 'hourly'  THEN l_bph := ROUND(ln.uom_bill_rate, 2);
        ELSIF LOWER(ln.uom) = 'daily'   THEN l_bph := ROUND(ln.uom_bill_rate / 8, 2);
        ELSIF LOWER(ln.uom) = 'weekly'  THEN l_bph := ROUND(ln.uom_bill_rate / 40, 2);
        ELSE
          BEGIN
            SELECT billable_hours INTO l_hours
              FROM oc_rc_uom_billable
             WHERE rate_card_id = l_rc_id
               AND LOWER(country) = LOWER(ln.country)
               AND ROWNUM = 1;
          EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
          IF l_hours IS NULL THEN
            BEGIN
              SELECT billable_hours INTO l_hours
                FROM oc_billable_hours
               WHERE LOWER(country) = LOWER(ln.country)
                 AND LOWER(uom)     = LOWER(ln.uom)
                 AND status         = 'Active'
                 AND effective_from = (
                       SELECT MAX(effective_from) FROM oc_billable_hours
                        WHERE LOWER(country) = LOWER(ln.country)
                          AND LOWER(uom)     = LOWER(ln.uom)
                          AND status         = 'Active');
            EXCEPTION WHEN NO_DATA_FOUND THEN l_hours := NULL; END;
          END IF;
          IF l_hours IS NOT NULL AND l_hours > 0 THEN
            l_bph := ROUND(ln.uom_bill_rate / l_hours, 2);
          END IF;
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

  ELSIF l_new_model = 'Capacity' THEN
    FOR ln IN (
      SELECT * FROM JSON_TABLE(l_body,'$.lines[*]' COLUMNS (
        line_no         NUMBER        PATH '$.lineNo',
        milestone_name  VARCHAR2(500) PATH '$.milestoneName',
        target_date_str VARCHAR2(50)  PATH '$.targetDate',
        fixed_amount    NUMBER        PATH '$.fixedAmount'))
    ) LOOP
      INSERT INTO oc_rc_milestone (
        rate_card_id, line_no, milestone_name, target_date,
        fixed_amount, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.milestone_name,
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_new_model = 'Milestone' THEN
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
              CASE WHEN ln.target_date_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.target_date_str,1,10),'YYYY-MM-DD') END,
              ln.fixed_amount, ln.sign_off_def, ln.impact,
              ln.percent_of_total, ln.accrual_status, l_user, SYSTIMESTAMP);
    END LOOP;
  END IF;

  IF l_reset = 'Y' THEN
    INSERT INTO oc_rate_card_approval (
      rate_card_id, action, prev_status, new_status, performed_by, comments)
    VALUES (l_rc_id, 'Edit', l_prev_status, l_new_status, l_user,
            CASE WHEN l_bump='Y'
              THEN 'Edited by ' || l_user || '. v' || l_prev_ver || ' preserved in history. Approval reset.'
              ELSE 'Edited by ' || l_user || ' in ' || l_prev_status || '. Approval reset to PendingL1.'
            END);
  END IF;

  COMMIT;
  :status_code := 200;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"prevStatus":"' || l_prev_status ||
        '","status":"' || l_new_status ||
        '","resetApproval":' || CASE WHEN l_reset='Y' THEN 'true' ELSE 'false' END || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT Verify
PROMPT ============================================================

SELECT e.estimation_number, e.opportunity_name AS est_opp, rc.opportunity_name AS rc_opp
  FROM oc_estimation e
  JOIN oc_rate_card rc ON rc.rate_card_id = e.rate_card_id
 WHERE e.rate_card_id IS NOT NULL
 ORDER BY e.estimation_id;

PROMPT >> 21_cascade_opp_name.sql complete.
