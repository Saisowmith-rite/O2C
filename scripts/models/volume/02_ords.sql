--==============================================================
-- models/volume/02_ords.sql
-- O2C Platform — Rate Card ORDS Module (oc.ratecard)
--
-- Base path: /oc/ratecards/
-- Endpoints:
--   GET   list                        → rate card summary list (filterable)
--   GET   :id                         → full RC + model-aware lines JSON
--   POST  create                      → new Draft RC (all models)
--   POST  :id/update                  → replace header + lines
--   POST  :id/copy                    → clone to new Draft
--   POST  :id/submit                  → Draft → PendingL1
--   POST  :id/approve-l1              → PendingL1 → PendingL2  (SOD)
--   POST  :id/approve-l2              → PendingL2 → Approved   (SOD)
--   POST  :id/reject                  → PendingL1|L2 → Rejected
--   POST  :id/cancel                  → any → Cancelled
--   GET   :id/history                 → version snapshots (desc)
--   GET   :id/additional-info         → T&M additional info + COLA + discounts
--   POST  :id/additional-info         → save/replace T&M additional info
--   GET   roles                       → role catalogue (filterable by client)
--   POST  roles/create                → add role
--   PUT   roles/:role_id              → update role
--   DELETE roles/:role_id             → delete role
--   GET   :id/billable-hours          → per-RC UOM billable hours config
--   POST  :id/billable-hours          → replace per-RC billable hours
--
-- Full rebuild (DELETE_MODULE first).
-- Final state: legacy 12 + 37 + new T&M/Milestone/Capacity structure.
-- Depends on: core/02, core/04_views, models/volume/01, models/tm/03,
--             models/milestone/01, models/tm/06_uom_billable_per_rc
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.ratecard'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.ratecard',
    p_base_path      => '/oc/ratecards/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Rate Card — model-aware (Volume / Labor T&M / Capacity / Milestone).'
  );
  COMMIT;
END;
/


-- ── GET /oc/ratecards/list ───────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'list');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => 'list', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT rate_card_id, rate_card_number, client_name,
             opportunity_name, currency_code, contract_number,
             status, revenue_model, version_no,
             effective_start_date, effective_end_date,
             line_count, created_by, created_on
        FROM v_oc_rate_card_summary
       WHERE (:status IS NULL OR status = :status)
         AND (:client_name IS NULL OR UPPER(client_name) LIKE '%' || UPPER(:client_name) || '%')
         AND (:revenue_model IS NULL OR revenue_model = :revenue_model)
       ORDER BY created_on DESC
    ]');
  COMMIT;
END;
/


-- ── GET /oc/ratecards/:id ────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id', p_method => 'GET',
    p_source_type => ORDS.source_type_media,
    p_source => q'~
SELECT 'application/json',
 JSON_OBJECT(
   'rateCardId'         VALUE rc.rate_card_id,
   'rateCardNumber'     VALUE rc.rate_card_number,
   'clientId'           VALUE rc.client_id,
   'clientName'         VALUE (SELECT customer_name FROM oc_customer WHERE customer_id = rc.client_id),
   'opportunityName'    VALUE rc.opportunity_name,
   'opportunityId'      VALUE rc.opportunity_id,
   'currencyCode'       VALUE rc.currency_code,
   'contractNumber'     VALUE rc.contract_number,
   'revenueModel'       VALUE rc.revenue_model,
   'status'             VALUE rc.status,
   'versionNo'          VALUE rc.version_no,
   'uom'                VALUE rc.uom,
   'estimatedRevenue'   VALUE rc.estimated_revenue,
   'effectiveStartDate' VALUE TO_CHAR(rc.effective_start_date, 'YYYY-MM-DD'),
   'effectiveEndDate'   VALUE TO_CHAR(rc.effective_end_date,   'YYYY-MM-DD'),
   'contractStartDate'  VALUE TO_CHAR(rc.contract_start_date,  'YYYY-MM-DD'),
   'contractEndDate'    VALUE TO_CHAR(rc.contract_end_date,    'YYYY-MM-DD'),
   'submittedBy'        VALUE rc.submitted_by,
   'submittedOn'        VALUE TO_CHAR(rc.submitted_on,   'YYYY-MM-DD"T"HH24:MI:SS'),
   'l1ApprovedBy'       VALUE rc.l1_approved_by,
   'l1ApprovedOn'       VALUE TO_CHAR(rc.l1_approved_on, 'YYYY-MM-DD"T"HH24:MI:SS'),
   'l2ApprovedBy'       VALUE rc.l2_approved_by,
   'l2ApprovedOn'       VALUE TO_CHAR(rc.l2_approved_on, 'YYYY-MM-DD"T"HH24:MI:SS'),
   'cancelledBy'        VALUE rc.cancelled_by,
   'rejectionReason'    VALUE rc.rejection_reason,
   'createdBy'          VALUE rc.created_by,
   'createdOn'          VALUE TO_CHAR(rc.created_on, 'YYYY-MM-DD"T"HH24:MI:SS'),
   'lines'              VALUE (
     CASE rc.revenue_model
       WHEN 'Volume' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'lineId'             VALUE vl.line_id,
              'lineNo'             VALUE vl.line_no,
              'itemId'             VALUE vl.item_id,
              'itemName'           VALUE (SELECT item_name FROM oc_catalogue_item WHERE item_id = vl.item_id),
              'unitId'             VALUE vl.unit_id,
              'unitName'           VALUE (SELECT unit_name FROM oc_catalogue_unit WHERE unit_id = vl.unit_id),
              'rateType'           VALUE vl.rate_type,
              'rate'               VALUE vl.rate,
              'fixedAmount'        VALUE vl.fixed_amount,
              'mbgApplicable'      VALUE vl.mbg_applicable,
              'mbgAmount'          VALUE vl.mbg_amount,
              'deadbandApplicable' VALUE vl.deadband_applicable,
              'deadbandType'       VALUE vl.deadband_type,
              'baselineVolume'     VALUE vl.baseline_volume,
              'upsidePct'          VALUE vl.upside_pct,
              'downsidePct'        VALUE vl.downside_pct,
              'arcUnitRate'        VALUE vl.arc_unit_rate,
              'rrcUnitRate'        VALUE vl.rrc_unit_rate,
              'revenueCalcFrom'    VALUE vl.revenue_calc_from,
              'quarterlyAdhoc'     VALUE vl.quarterly_adhoc,
              'location'           VALUE vl.location,
              'effectiveStartDate' VALUE TO_CHAR(vl.effective_start_date, 'YYYY-MM-DD'),
              'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,   'YYYY-MM-DD'),
              'slabs' VALUE (
                SELECT JSON_ARRAYAGG(
                  JSON_OBJECT(
                    'slabNo'     VALUE s.slab_no,
                    'volumeFrom' VALUE s.volume_from,
                    'volumeTo'   VALUE s.volume_to,
                    'slabRate'   VALUE s.slab_rate)
                  ORDER BY s.slab_no RETURNING CLOB)
                FROM oc_rc_vol_slab s WHERE s.line_id = vl.line_id),
              'tiers' VALUE (
                SELECT JSON_ARRAYAGG(
                  JSON_OBJECT(
                    'direction'         VALUE t.direction,
                    'tierNo'            VALUE t.tier_no,
                    'tierLabel'         VALUE t.tier_label,
                    'unitRateChangePct' VALUE t.unit_rate_change_pct,
                    'tierUnitRate'      VALUE t.tier_unit_rate,
                    'tierAmount'        VALUE t.tier_amount,
                    'volumeFrom'        VALUE t.volume_from,
                    'volumeTo'          VALUE t.volume_to)
                  ORDER BY t.direction, t.tier_no RETURNING CLOB)
                FROM oc_rc_vol_tier t WHERE t.line_id = vl.line_id),
              'locations' VALUE (
                SELECT JSON_ARRAYAGG(
                  JSON_OBJECT(
                    'countryId'   VALUE loc.country_id,
                    'countryName' VALUE (SELECT country_name FROM oc_country WHERE country_id = loc.country_id),
                    'countryCode' VALUE (SELECT country_code FROM oc_country WHERE country_id = loc.country_id))
                  ORDER BY loc.country_id RETURNING CLOB)
                FROM oc_rc_vol_line_location loc WHERE loc.line_id = vl.line_id)
              RETURNING CLOB)
            ORDER BY vl.line_no RETURNING CLOB)
          FROM oc_rc_vol_line vl WHERE vl.rate_card_id = rc.rate_card_id)
       WHEN 'Labor / T&M' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'lineId'             VALUE ll.line_id,
              'lineNo'             VALUE ll.line_no,
              'roleCatalogueId'    VALUE ll.role_catalogue_id,
              'roleName'           VALUE ll.role_name,
              'bandGrade'          VALUE ll.band_grade,
              'country'            VALUE ll.country,
              'uom'                VALUE ll.uom,
              'uomBillRate'        VALUE ll.uom_bill_rate,
              'billRatePerHour'    VALUE ll.bill_rate_per_hour,
              'effectiveStartDate' VALUE TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD'),
              'effectiveEndDate'   VALUE TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD')
              RETURNING CLOB)
            ORDER BY ll.line_no RETURNING CLOB)
          FROM oc_rc_labor_line ll WHERE ll.rate_card_id = rc.rate_card_id)
       WHEN 'Capacity' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'milestoneId'   VALUE m.milestone_id,
              'lineNo'        VALUE m.line_no,
              'milestoneName' VALUE m.milestone_name,
              'targetDate'    VALUE TO_CHAR(m.target_date, 'YYYY-MM-DD'),
              'fixedAmount'   VALUE m.fixed_amount
              RETURNING CLOB)
            ORDER BY m.line_no RETURNING CLOB)
          FROM oc_rc_milestone m WHERE m.rate_card_id = rc.rate_card_id)
       WHEN 'Milestone' THEN
         (SELECT JSON_ARRAYAGG(
            JSON_OBJECT(
              'milestoneId'       VALUE m.milestone_id,
              'lineNo'            VALUE m.line_no,
              'milestoneName'     VALUE m.milestone_name,
              'targetDate'        VALUE TO_CHAR(m.target_date, 'YYYY-MM-DD'),
              'fixedAmount'       VALUE m.fixed_amount,
              'signOffDefinition' VALUE m.sign_off_definition,
              'impact'            VALUE m.impact,
              'percentOfTotal'    VALUE m.percent_of_total,
              'accrualStatus'     VALUE m.accrual_status
              RETURNING CLOB)
            ORDER BY m.line_no RETURNING CLOB)
          FROM oc_rc_milestone m WHERE m.rate_card_id = rc.rate_card_id)
       ELSE TO_CLOB('[]')
     END
   ) FORMAT JSON
   RETURNING CLOB)
  FROM oc_rate_card rc
 WHERE rc.rate_card_id = :id
    ~');
  COMMIT;
END;
/


-- ── POST /oc/ratecards/create ────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => 'create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body  CLOB          := :body_text;
  l_user  VARCHAR2(100) := JSON_VALUE(l_body,'$.createdBy');
  l_model VARCHAR2(30)  := NVL(JSON_VALUE(l_body,'$.revenueModel'),'Volume');
  l_rc_id NUMBER;
  l_rc_num VARCHAR2(40);
  l_line_id NUMBER;
  l_bph     NUMBER;
  l_hours   NUMBER;
BEGIN
  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    revenue_model, uom, estimated_revenue,
    effective_start_date, effective_end_date,
    contract_start_date,  contract_end_date)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.clientId')),
    JSON_VALUE(l_body,'$.opportunityName'),
    JSON_VALUE(l_body,'$.opportunityId'),
    JSON_VALUE(l_body,'$.currencyCode'),
    JSON_VALUE(l_body,'$.contractNumber'),
    'Draft', 1, l_user, l_model,
    JSON_VALUE(l_body,'$.uom'),
    TO_NUMBER(JSON_VALUE(l_body,'$.estimatedRevenue')),
    CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD') END,
    CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate')   IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),  1,10),'YYYY-MM-DD') END,
    CASE WHEN JSON_VALUE(l_body,'$.contractStartDate')  IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractStartDate'), 1,10),'YYYY-MM-DD') END,
    CASE WHEN JSON_VALUE(l_body,'$.contractEndDate')    IS NULL THEN NULL
         ELSE TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.contractEndDate'),   1,10),'YYYY-MM-DD') END)
  RETURNING rate_card_id, rate_card_number INTO l_rc_id, l_rc_num;

  IF l_model = 'Volume' THEN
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
        location            VARCHAR2(1000) PATH '$.location',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers',
        locations_json      CLOB FORMAT JSON PATH '$.locations'))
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
        location,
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
              ln.location,
              l_user, SYSTIMESTAMP)
      RETURNING line_id INTO l_line_id;

      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, GREATEST(NVL(s.volume_from,1),1), s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json,'$[*]' COLUMNS (
               slab_no     NUMBER PATH '$.slabNo',
               volume_from NUMBER PATH '$.volumeFrom',
               volume_to   NUMBER PATH '$.volumeTo',
               slab_rate   NUMBER PATH '$.slabRate')) s;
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
               direction            VARCHAR2(3)  PATH '$.direction',
               tier_no              NUMBER       PATH '$.tierNo',
               tier_label           VARCHAR2(30) PATH '$.tierLabel',
               unit_rate_change_pct NUMBER       PATH '$.unitRateChangePct',
               tier_unit_rate       NUMBER       PATH '$.tierUnitRate',
               tier_amount          NUMBER       PATH '$.tierAmount',
               volume_from          NUMBER       PATH '$.volumeFrom',
               volume_to            NUMBER       PATH '$.volumeTo')) t;
      END IF;

      IF ln.locations_json IS NOT NULL AND ln.locations_json != '[]' THEN
        INSERT INTO oc_rc_vol_line_location (line_id, country_id, created_by, created_on)
        SELECT l_line_id, loc.country_id, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.locations_json,'$[*]' COLUMNS (
               country_id NUMBER PATH '$.countryId')) loc
         WHERE loc.country_id IS NOT NULL;
      END IF;
    END LOOP;

  ELSIF l_model = 'Labor / T&M' THEN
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
          IF l_hours IS NOT NULL AND l_hours > 0 THEN
            l_bph := ROUND(ln.uom_bill_rate / l_hours, 2);
          END IF;
        END IF;
      END IF;
      INSERT INTO oc_rc_labor_line (
        rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
        country, uom, uom_bill_rate, bill_rate_per_hour,
        effective_start_date, effective_end_date, created_by, created_on)
      VALUES (l_rc_id, ln.line_no, ln.role_catalogue_id, ln.role_name, ln.band_grade,
              ln.country, ln.uom, ln.uom_bill_rate, l_bph,
              CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
              CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
              l_user, SYSTIMESTAMP);
    END LOOP;

  ELSIF l_model = 'Capacity' THEN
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

  ELSIF l_model = 'Milestone' THEN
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

  COMMIT;
  :status_code := 201;
  HTP.P('{"rateCardId":' || l_rc_id || ',"rateCardNumber":"' || l_rc_num || '","status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── POST /oc/ratecards/:id/update ───────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/update');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/update', p_method => 'POST',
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
  l_bph             NUMBER;
  l_hours           NUMBER;
  l_processed_lines SYS.ODCINUMBERLIST := SYS.ODCINUMBERLIST();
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
                 'effectiveEndDate'   VALUE TO_CHAR(vl.effective_end_date,  'YYYY-MM-DD'),
                 'locations' VALUE (
                   SELECT JSON_ARRAYAGG(
                     JSON_OBJECT('countryId' VALUE loc.country_id,
                       'countryName' VALUE (SELECT country_name FROM oc_country WHERE country_id = loc.country_id))
                     ORDER BY loc.country_id RETURNING CLOB)
                   FROM oc_rc_vol_line_location loc WHERE loc.line_id = vl.line_id)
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

  -- Cascade opportunity name and effective dates to all estimations linked to this RC
  UPDATE oc_estimation
     SET opportunity_name = CASE WHEN JSON_VALUE(l_body,'$.opportunityName') IS NOT NULL
                                 THEN JSON_VALUE(l_body,'$.opportunityName')
                                 ELSE opportunity_name END,
         start_date       = CASE WHEN JSON_VALUE(l_body,'$.effectiveStartDate') IS NOT NULL
                                 THEN TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveStartDate'),1,10),'YYYY-MM-DD')
                                 ELSE start_date END,
         end_date         = CASE WHEN JSON_VALUE(l_body,'$.effectiveEndDate') IS NOT NULL
                                 THEN TO_DATE(SUBSTR(JSON_VALUE(l_body,'$.effectiveEndDate'),1,10),'YYYY-MM-DD')
                                 ELSE end_date END,
         updated_on       = SYSTIMESTAMP
   WHERE rate_card_id = l_rc_id;

  l_new_model := NVL(JSON_VALUE(l_body,'$.revenueModel'), l_model);

  -- Milestone lines have no FK references from estimations — safe to delete/re-insert.
  -- Labor lines DO have FK references (FK_OC_ERLS_LABOR_LINE) — handled with UPSERT below.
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
        location            VARCHAR2(1000) PATH '$.location',
        slabs_json          CLOB FORMAT JSON PATH '$.slabs',
        tiers_json          CLOB FORMAT JSON PATH '$.tiers',
        locations_json      CLOB FORMAT JSON PATH '$.locations'))
    ) LOOP
      -- UPSERT: update existing line (preserves line_id so FK from estimations stays valid);
      -- insert only when line_no is new on this rate card.
      UPDATE oc_rc_vol_line
         SET item_id              = ln.item_id,
             unit_id              = ln.unit_id,
             rate_type            = ln.rate_type,
             rate                 = ln.rate,
             fixed_amount         = ln.fixed_amount,
             mbg_applicable       = NVL(ln.mbg_applicable,'No'),
             mbg_amount           = ln.mbg_amount,
             deadband_applicable  = NVL(ln.deadband_applicable,'No'),
             deadband_type        = ln.deadband_type,
             baseline_volume      = ln.baseline_volume,
             upside_pct           = ln.upside_pct,
             downside_pct         = ln.downside_pct,
             arc_unit_rate        = ln.arc_unit_rate,
             rrc_unit_rate        = ln.rrc_unit_rate,
             revenue_calc_from    = ln.revenue_calc_from,
             quarterly_adhoc      = NVL(ln.quarterly_adhoc,'No'),
             effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL
                                         ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
             effective_end_date   = CASE WHEN ln.eff_end_str   IS NULL THEN NULL
                                         ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
             location             = ln.location,
             updated_by           = l_user,
             updated_on           = SYSTIMESTAMP
       WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;

      IF SQL%ROWCOUNT = 0 THEN
        INSERT INTO oc_rc_vol_line (
          rate_card_id, line_no, item_id, unit_id,
          rate_type, rate, fixed_amount,
          mbg_applicable, mbg_amount,
          deadband_applicable, deadband_type,
          baseline_volume, upside_pct, downside_pct,
          arc_unit_rate, rrc_unit_rate,
          revenue_calc_from, quarterly_adhoc,
          effective_start_date, effective_end_date,
          location,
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
                ln.location,
                l_user, SYSTIMESTAMP)
        RETURNING line_id INTO l_line_id;
      ELSE
        SELECT line_id INTO l_line_id
          FROM oc_rc_vol_line
         WHERE rate_card_id = l_rc_id AND line_no = ln.line_no;
      END IF;

      l_processed_lines.EXTEND;
      l_processed_lines(l_processed_lines.LAST) := ln.line_no;

      -- Slabs: delete+insert is safe (nothing FKs to oc_rc_vol_slab).
      -- GREATEST guard ensures volume_from is never stored as 0.
      DELETE FROM oc_rc_vol_slab WHERE line_id = l_line_id;
      IF ln.slabs_json IS NOT NULL AND ln.slabs_json != '[]' THEN
        INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
        SELECT l_line_id, s.slab_no, GREATEST(NVL(s.volume_from,1),1), s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.slabs_json,'$[*]' COLUMNS (
               slab_no NUMBER PATH '$.slabNo', volume_from NUMBER PATH '$.volumeFrom',
               volume_to NUMBER PATH '$.volumeTo', slab_rate NUMBER PATH '$.slabRate')) s;
      END IF;

      -- Tiers: delete+insert is safe (nothing FKs to oc_rc_vol_tier).
      DELETE FROM oc_rc_vol_tier WHERE line_id = l_line_id;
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

      -- Locations: delete+insert is safe (nothing FKs to oc_rc_vol_line_location).
      DELETE FROM oc_rc_vol_line_location WHERE line_id = l_line_id;
      IF ln.locations_json IS NOT NULL AND ln.locations_json != '[]' THEN
        INSERT INTO oc_rc_vol_line_location (line_id, country_id, created_by, created_on)
        SELECT l_line_id, loc.country_id, l_user, SYSTIMESTAMP
          FROM JSON_TABLE(ln.locations_json,'$[*]' COLUMNS (
               country_id NUMBER PATH '$.countryId')) loc
         WHERE loc.country_id IS NOT NULL;
      END IF;
    END LOOP;

    -- Drop vol lines removed from the payload only when they are not referenced by any estimation.
    -- Lines still linked to an estimation are intentionally left in place.
    DELETE FROM oc_rc_vol_line vl
     WHERE vl.rate_card_id = l_rc_id
       AND vl.line_no NOT IN (SELECT COLUMN_VALUE FROM TABLE(l_processed_lines))
       AND NOT EXISTS (SELECT 1 FROM oc_est_vol_line ev WHERE ev.rate_card_line_id = vl.line_id);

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
      -- Recalculate bill_rate_per_hour server-side using rate-card-specific
      -- billable hours first, then falling back to global defaults.
      l_bph := NULL; l_hours := NULL;
      IF ln.uom_bill_rate IS NOT NULL THEN
        IF    LOWER(ln.uom) = 'hourly'  THEN l_bph := ROUND(ln.uom_bill_rate, 2);
        ELSIF LOWER(ln.uom) = 'daily'   THEN l_bph := ROUND(ln.uom_bill_rate / 8, 2);
        ELSIF LOWER(ln.uom) = 'weekly'  THEN l_bph := ROUND(ln.uom_bill_rate / 40, 2);
        ELSE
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
          IF l_hours IS NOT NULL AND l_hours > 0 THEN
            l_bph := ROUND(ln.uom_bill_rate / l_hours, 2);
          END IF;
        END IF;
      END IF;
      -- UPSERT: update existing line (preserves line_id so FK from RLS stays valid);
      -- insert only when line_no is new on this rate card.
      UPDATE oc_rc_labor_line
         SET role_catalogue_id    = ln.role_catalogue_id,
             role_name            = ln.role_name,
             band_grade           = ln.band_grade,
             country              = ln.country,
             uom                  = ln.uom,
             uom_bill_rate        = ln.uom_bill_rate,
             bill_rate_per_hour   = l_bph,
             effective_start_date = CASE WHEN ln.eff_start_str IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_start_str,1,10),'YYYY-MM-DD') END,
             effective_end_date   = CASE WHEN ln.eff_end_str   IS NULL THEN NULL ELSE TO_DATE(SUBSTR(ln.eff_end_str,  1,10),'YYYY-MM-DD') END,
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

      l_processed_lines.EXTEND;
      l_processed_lines(l_processed_lines.LAST) := ln.line_no;
    END LOOP;

    -- Drop labor lines removed from the payload only when no RLS line references them.
    DELETE FROM oc_rc_labor_line ll
     WHERE ll.rate_card_id = l_rc_id
       AND ll.line_no NOT IN (SELECT COLUMN_VALUE FROM TABLE(l_processed_lines))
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

  -- Recalculate stored revenues for all estimations whose vol lines reference this rate card
  FOR v_est IN (
    SELECT DISTINCT evl.estimation_id
      FROM oc_est_vol_line evl
      JOIN oc_rc_vol_line  rcl ON rcl.line_id = evl.rate_card_line_id
     WHERE rcl.rate_card_id = l_rc_id AND evl.is_active = 'Y'
  ) LOOP
    BEGIN
      pkg_oc_estimation.save_estimation(v_est.estimation_id, l_user);
    EXCEPTION WHEN OTHERS THEN NULL; END;
  END LOOP;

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


-- ── POST /oc/ratecards/:id/copy ──────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/copy');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/copy', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_user VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_new  NUMBER;
  l_src  oc_rate_card%ROWTYPE;
BEGIN
  SELECT * INTO l_src FROM oc_rate_card WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card (
    client_id, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by,
    revenue_model, uom, estimated_revenue,
    effective_start_date, effective_end_date,
    contract_start_date,  contract_end_date)
  VALUES (
    l_src.client_id, l_src.opportunity_name, l_src.opportunity_id,
    l_src.currency_code, l_src.contract_number,
    'Draft', 1, l_user,
    l_src.revenue_model, l_src.uom, l_src.estimated_revenue,
    l_src.effective_start_date, l_src.effective_end_date,
    l_src.contract_start_date,  l_src.contract_end_date)
  RETURNING rate_card_id INTO l_new;

  IF NVL(l_src.revenue_model,'Volume') = 'Volume' THEN
    INSERT INTO oc_rc_vol_line (
      rate_card_id, line_no, item_id, unit_id,
      rate_type, rate, fixed_amount,
      mbg_applicable, mbg_amount,
      deadband_applicable, deadband_type,
      baseline_volume, upside_pct, downside_pct,
      arc_unit_rate, rrc_unit_rate,
      revenue_calc_from, quarterly_adhoc,
      effective_start_date, effective_end_date,
      location,
      created_by, created_on)
    SELECT l_new, line_no, item_id, unit_id,
           rate_type, rate, fixed_amount,
           mbg_applicable, mbg_amount,
           deadband_applicable, deadband_type,
           baseline_volume, upside_pct, downside_pct,
           arc_unit_rate, rrc_unit_rate,
           revenue_calc_from, quarterly_adhoc,
           effective_start_date, effective_end_date,
           location,
           l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line WHERE rate_card_id = :id;

    INSERT INTO oc_rc_vol_slab (line_id, slab_no, volume_from, volume_to, slab_rate, created_by, created_on)
    SELECT nl.line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_slab  s ON s.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

    INSERT INTO oc_rc_vol_tier (
      line_id, direction, tier_no, tier_label,
      unit_rate_change_pct, tier_unit_rate, tier_amount,
      volume_from, volume_to, created_by, created_on)
    SELECT nl.line_id, t.direction, t.tier_no, t.tier_label,
           t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
           t.volume_from, t.volume_to, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_tier  t ON t.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

    INSERT INTO oc_rc_vol_line_location (line_id, country_id, created_by, created_on)
    SELECT nl.line_id, loc.country_id, l_user, SYSTIMESTAMP
      FROM oc_rc_vol_line ol
      JOIN oc_rc_vol_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
      JOIN oc_rc_vol_line_location loc ON loc.line_id = ol.line_id
     WHERE ol.rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Capacity' THEN
    INSERT INTO oc_rc_milestone (
      rate_card_id, line_no, milestone_name, target_date,
      fixed_amount, created_by, created_on)
    SELECT l_new, line_no, milestone_name, target_date,
           fixed_amount, l_user, SYSTIMESTAMP
      FROM oc_rc_milestone WHERE rate_card_id = :id;

  ELSIF l_src.revenue_model = 'Milestone' THEN
    INSERT INTO oc_rc_milestone (
      rate_card_id, line_no, milestone_name, target_date,
      fixed_amount, sign_off_definition, impact,
      percent_of_total, accrual_status, created_by, created_on)
    SELECT l_new, line_no, milestone_name, target_date,
           fixed_amount, sign_off_definition, impact,
           percent_of_total, accrual_status, l_user, SYSTIMESTAMP
      FROM oc_rc_milestone WHERE rate_card_id = :id;
  END IF;

  -- Labour rates exist on every model: primary lines on Labor / T&M cards,
  -- Labour Rates tab on Volume / Capacity / Milestone cards — copy them
  -- regardless of revenue model.
  INSERT INTO oc_rc_labor_line (
    rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
    country, uom, uom_bill_rate, bill_rate_per_hour,
    effective_start_date, effective_end_date, created_by, created_on)
  SELECT l_new, line_no, role_catalogue_id, role_name, band_grade,
         country, uom, uom_bill_rate, bill_rate_per_hour,
         effective_start_date, effective_end_date, l_user, SYSTIMESTAMP
    FROM oc_rc_labor_line WHERE rate_card_id = :id;

  -- Per-rate-card UOM billable-hours overrides feed the bill_rate_per_hour
  -- derivation when labour lines are edited later — copy them with the card.
  INSERT INTO oc_rc_uom_billable (rate_card_id, country, billable_hours, created_by, created_on)
  SELECT l_new, country, billable_hours, l_user, SYSTIMESTAMP
    FROM oc_rc_uom_billable WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (l_new, 'Copy', NULL, 'Draft', l_user, 'Copied from rate_card_id=' || :id);

  COMMIT;
  :status_code := 201;
  HTP.P('{"rateCardId":' || l_new || ',"status":"Draft"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/ratecards/:id/approvals — full approval trail for one card ──
-- The Approval History page and rate card detail previously read the
-- auto-REST /oc_rate_card_approvals/ collection (25-row pages, q filter);
-- this returns the card's complete trail in one response.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id/approvals');
  ORDS.DEFINE_HANDLER(
    p_module_name=>'oc.ratecard', p_pattern=>':id/approvals', p_method=>'GET',
    p_source_type=>ORDS.source_type_collection_feed,
    p_items_per_page=>0,
    p_source=>q'[
  SELECT approval_id, rate_card_id, action, prev_status, new_status,
         performed_by,
         TO_CHAR(performed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS performed_on,
         comments
    FROM oc_rate_card_approval
   WHERE rate_card_id = :id
   ORDER BY performed_on, approval_id
    ]');
  COMMIT;
END;
/


-- ── State transitions: submit / approve-l1 / approve-l2 / reject / cancel ──
-- Variable injection pattern: ']' closes first q-string, var is concatenated,
-- q'[' opens next q-string so the loop variable value is baked into the source.
BEGIN
  FOR a IN (
    SELECT 'submit'     pat, 'Submit'    act, 'Draft'                              from_st, 'PendingL1' to_st FROM dual UNION ALL
    SELECT 'approve-l1','ApproveL1','PendingL1',                                  'PendingL2' FROM dual UNION ALL
    SELECT 'approve-l2','ApproveL2','PendingL2',                                  'Approved'  FROM dual UNION ALL
    SELECT 'reject',    'Reject',   'PendingL1,PendingL2',                        'Rejected'  FROM dual UNION ALL
    SELECT 'cancel',    'Cancel',   'Draft,PendingL1,PendingL2,Approved,Rejected','Cancelled' FROM dual
  ) LOOP
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/' || a.pat);
    ORDS.DEFINE_HANDLER(
      p_module_name   => 'oc.ratecard',
      p_pattern       => ':id/' || a.pat,
      p_method        => 'POST',
      p_source_type   => ORDS.source_type_plsql,
      p_mimes_allowed => 'application/json',
      p_source        => q'[
DECLARE
  l_body     CLOB          := :body_text;
  l_user     VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev     VARCHAR2(20);
  l_allowed  VARCHAR2(200) := ']' || a.from_st || q'[';
  l_to       VARCHAR2(20)  := ']' || a.to_st   || q'[';
  l_action   VARCHAR2(30)  := ']' || a.act     || q'[';
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card WHERE rate_card_id = :id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    :status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev || ' via ' || l_action || '"}');
    RETURN;
  END IF;

  IF l_action = 'ApproveL1' THEN
    DECLARE l_sub VARCHAR2(100); BEGIN
      SELECT submitted_by INTO l_sub FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}'); RETURN;
      END IF;
    END;
  ELSIF l_action = 'ApproveL2' THEN
    DECLARE l_l1 VARCHAR2(100); BEGIN
      SELECT l1_approved_by INTO l_l1 FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}'); RETURN;
      END IF;
    END;
  END IF;

  UPDATE oc_rate_card
     SET status           = l_to,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP,
         submitted_by     = CASE WHEN l_action='Submit'    THEN l_user ELSE submitted_by     END,
         submitted_on     = CASE WHEN l_action='Submit'    THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by   = CASE WHEN l_action='ApproveL1' THEN l_user ELSE l1_approved_by   END,
         l1_approved_on   = CASE WHEN l_action='ApproveL1' THEN SYSTIMESTAMP ELSE l1_approved_on END,
         l2_approved_by   = CASE WHEN l_action='ApproveL2' THEN l_user ELSE l2_approved_by   END,
         l2_approved_on   = CASE WHEN l_action='ApproveL2' THEN SYSTIMESTAMP ELSE l2_approved_on END,
         cancelled_by     = CASE WHEN l_action='Cancel'    THEN l_user ELSE cancelled_by     END,
         cancelled_on     = CASE WHEN l_action='Cancel'    THEN SYSTIMESTAMP ELSE cancelled_on END,
         rejection_reason = CASE WHEN l_action='Reject'    THEN l_comments ELSE rejection_reason END
   WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (:id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || :id ||
        ',"prevStatus":"' || l_prev || '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
      ]');
  END LOOP;
  COMMIT;
END;
/

-- ── GET /oc/ratecards/roles ──────────────────────────────────
-- listRoleCatalogue: list client roles (filter by client_id, status)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'roles');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => 'roles', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT r.role_id, r.customer_id, c.customer_name AS client_name,
             r.role_name, r.band_grade, r.country, r.skill_tags,
             r.description, r.status
        FROM oc_role_catalogue r
        JOIN oc_customer c ON c.customer_id = r.customer_id
       WHERE (:client_id IS NULL OR r.customer_id = TO_NUMBER(:client_id))
         AND (:status    IS NULL OR r.status = :status)
       ORDER BY c.customer_name, UPPER(r.role_name), r.band_grade
    ]');
  COMMIT;
END;
/

-- ── POST /oc/ratecards/roles/create ──────────────────────────
-- createRole: add a role to the catalogue
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'roles/create');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => 'roles/create', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
  l_id   NUMBER;
BEGIN
  INSERT INTO oc_role_catalogue
    (customer_id, role_name, band_grade, country, skill_tags, description, status, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_body,'$.client_id')),
    JSON_VALUE(l_body,'$.role_name'),
    JSON_VALUE(l_body,'$.band_grade'),
    JSON_VALUE(l_body,'$.country'),
    JSON_VALUE(l_body,'$.skill_tags'),
    JSON_VALUE(l_body,'$.description'),
    NVL(JSON_VALUE(l_body,'$.status'),'Active'),
    NVL(JSON_VALUE(l_body,'$.created_by'),'VBCS')
  ) RETURNING role_id INTO l_id;
  COMMIT;
  HTP.P('{"roleId":' || l_id || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── PUT /oc/ratecards/roles/:role_id ─────────────────────────
-- updateRole: update a role in the catalogue
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => 'roles/:role_id');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => 'roles/:role_id', p_method => 'PUT',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB := :body_text;
BEGIN
  UPDATE oc_role_catalogue
     SET role_name  = NVL(JSON_VALUE(l_body,'$.role_name'),  role_name),
         band_grade = NVL(JSON_VALUE(l_body,'$.band_grade'), band_grade),
         country    = NVL(JSON_VALUE(l_body,'$.country'),    country),
         skill_tags = JSON_VALUE(l_body,'$.skill_tags'),
         status     = NVL(JSON_VALUE(l_body,'$.status'),     status),
         updated_by = NVL(JSON_VALUE(l_body,'$.updated_by'),'VBCS'),
         updated_on = SYSTIMESTAMP
   WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Role not found"}');
  ELSE COMMIT; HTP.P('{"roleId":' || :role_id || ',"status":"updated"}'); END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

-- ── DELETE /oc/ratecards/roles/:role_id ──────────────────────
-- deleteRole: remove a role from the catalogue
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => 'roles/:role_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
BEGIN
  DELETE FROM oc_role_catalogue WHERE role_id = :role_id;
  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404; HTP.P('{"error":"Role not found"}');
  ELSE COMMIT; HTP.P('{"status":"deleted"}'); END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');
  COMMIT;
END;
/

-- ── GET /oc/ratecards/:id/history ────────────────────────────
-- getRateCardHistory: version snapshots for a rate card (desc order)
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/history');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id/history', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_items CLOB;
  l_count NUMBER;
BEGIN
  SELECT NVL(
           JSON_ARRAYAGG(
             JSON_OBJECT(
               'history_id'    VALUE h.history_id,
               'rate_card_id'  VALUE h.rate_card_id,
               'version_no'    VALUE h.version_no,
               'snapshot_json' VALUE h.snapshot_json FORMAT JSON,
               'created_by'    VALUE h.created_by,
               'created_on'    VALUE TO_CHAR(h.created_on, 'YYYY-MM-DD"T"HH24:MI:SS')
               RETURNING CLOB) ORDER BY h.version_no DESC RETURNING CLOB),
           TO_CLOB('[]'))
    INTO l_items
    FROM oc_rate_card_history h
   WHERE h.rate_card_id = :id;

  SELECT COUNT(*) INTO l_count FROM oc_rate_card_history WHERE rate_card_id = :id;

  OWA_UTIL.MIME_HEADER('application/json', TRUE);
  :status_code := 200;
  HTP.P('{"items":' || l_items || ',"hasMore":false,"count":' || l_count || '}');
EXCEPTION WHEN OTHERS THEN
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/ratecards/:id/additional-info ────────────────────
-- getAdditionalInfo: build JSON response from structured tables
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/additional-info');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id/additional-info', p_method => 'GET',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  l_info  oc_rc_info%ROWTYPE;
  l_cola  CLOB := '[';
  l_slabs CLOB := '[';
  l_json  CLOB;
  l_cnt   NUMBER;
  l_first BOOLEAN;
BEGIN
  SELECT COUNT(*) INTO l_cnt FROM oc_rc_info WHERE rate_card_id = :id;
  IF l_cnt = 0 THEN
    OWA_UTIL.MIME_HEADER('application/json', TRUE);
    :status_code := 200;
    HTP.P('{"flatDiscountOnsite":null,"flatDiscountOffshore":null,"volDiscountApplicable":"No","discountFrequency":null,"volDiscountType":"Flat Rate","volFlatDiscount":null,"volSlabEntries":[],"cappedHoursOnsite":null,"cappedHoursOffshore":null,"colaEntries":[],"billingCapPeriod":null,"billingCapDayAmt":null,"billingCapWeekAmt":null,"billingCapFortnightAmt":null,"billingCapMonthAmt":null,"billingCapYearAmt":null,"overtimeApplicable":"No","shiftApplicable":"No","leaveLossCoverage":"No"}');
    RETURN;
  END IF;
  SELECT * INTO l_info FROM oc_rc_info WHERE rate_card_id = :id;

  -- Build colaEntries array
  l_first := TRUE;
  FOR r IN (
    SELECT country, cola_pct, description,
           TO_CHAR(from_date,'YYYY-MM-DD') AS from_dt,
           TO_CHAR(to_date,  'YYYY-MM-DD') AS to_dt
    FROM oc_rc_cola WHERE rate_card_id = :id ORDER BY from_date, country
  ) LOOP
    IF NOT l_first THEN l_cola := l_cola || ','; END IF;
    l_cola := l_cola ||
      '{"country":"'     || REPLACE(r.country,'"','\"')     || '"' ||
      ',"colaPercent":'  || r.cola_pct ||
      ',"description":'  || CASE WHEN r.description IS NULL THEN 'null' ELSE '"' || REPLACE(r.description,'"','\"') || '"' END ||
      ',"fromDate":"'    || r.from_dt  || '"' ||
      ',"toDate":'       || CASE WHEN r.to_dt IS NULL THEN 'null' ELSE '"' || r.to_dt || '"' END || '}';
    l_first := FALSE;
  END LOOP;
  l_cola := l_cola || ']';

  -- Build volSlabEntries array
  l_first := TRUE;
  FOR r IN (
    SELECT slab_no, revenue_from, revenue_to, discount_pct
    FROM oc_rc_discount WHERE rate_card_id = :id ORDER BY slab_no
  ) LOOP
    IF NOT l_first THEN l_slabs := l_slabs || ','; END IF;
    l_slabs := l_slabs ||
      '{"entryNo":'     || r.slab_no ||
      ',"revenueFrom":' || r.revenue_from ||
      ',"revenueTo":'   || NVL(TO_CHAR(r.revenue_to), 'null') ||
      ',"discountPct":' || r.discount_pct || '}';
    l_first := FALSE;
  END LOOP;
  l_slabs := l_slabs || ']';

  -- Assemble final JSON
  l_json :=
    '{"flatDiscountOnsite":'      || NVL(TO_CHAR(l_info.flat_discount_onsite),      'null') ||
    ',"flatDiscountOffshore":'    || NVL(TO_CHAR(l_info.flat_discount_offshore),    'null') ||
    ',"volDiscountApplicable":"'  || NVL(l_info.vol_discount_applicable,  'No')     || '"'  ||
    ',"discountFrequency":'       || CASE WHEN l_info.discount_frequency IS NULL THEN 'null' ELSE '"' || l_info.discount_frequency || '"' END ||
    ',"volDiscountType":"'        || NVL(l_info.vol_discount_type,        'Flat Rate') || '"' ||
    ',"volFlatDiscount":'         || NVL(TO_CHAR(l_info.vol_flat_discount),         'null') ||
    ',"volSlabEntries":'          || l_slabs ||
    ',"cappedHoursOnsite":'       || NVL(TO_CHAR(l_info.capped_hours_onsite),       'null') ||
    ',"cappedHoursOffshore":'     || NVL(TO_CHAR(l_info.capped_hours_offshore),     'null') ||
    ',"colaEntries":'             || l_cola ||
    ',"billingCapPeriod":'        || CASE WHEN l_info.billing_cap_period IS NULL THEN 'null' ELSE '"' || l_info.billing_cap_period || '"' END ||
    ',"billingCapDayAmt":'        || NVL(TO_CHAR(l_info.billing_cap_day_amt),       'null') ||
    ',"billingCapWeekAmt":'       || NVL(TO_CHAR(l_info.billing_cap_week_amt),      'null') ||
    ',"billingCapFortnightAmt":'  || NVL(TO_CHAR(l_info.billing_cap_fortnight_amt), 'null') ||
    ',"billingCapMonthAmt":'      || NVL(TO_CHAR(l_info.billing_cap_month_amt),     'null') ||
    ',"billingCapYearAmt":'       || NVL(TO_CHAR(l_info.billing_cap_year_amt),      'null') ||
    ',"overtimeApplicable":"'     || NVL(l_info.overtime_applicable,      'No')     || '"'  ||
    ',"shiftApplicable":"'        || NVL(l_info.shift_applicable,         'No')     || '"'  ||
    ',"leaveLossCoverage":"'      || NVL(l_info.leave_loss_coverage,      'No')     || '"}';

  OWA_UTIL.MIME_HEADER('application/json', TRUE);
  :status_code := 200;
  HTP.P(l_json);
END;
    ~');
  COMMIT;
END;
/

-- ── POST /oc/ratecards/:id/additional-info ────────────────────
-- saveAdditionalInfo: UPSERT into structured tables
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/additional-info', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB          := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body, '$.createdBy'), 'system');
  l_cnt  NUMBER;
BEGIN
  -- UPSERT oc_rc_info
  SELECT COUNT(*) INTO l_cnt FROM oc_rc_info WHERE rate_card_id = :id;
  IF l_cnt > 0 THEN
    UPDATE oc_rc_info SET
      flat_discount_onsite      = TO_NUMBER(JSON_VALUE(l_body, '$.flatDiscountOnsite')),
      flat_discount_offshore    = TO_NUMBER(JSON_VALUE(l_body, '$.flatDiscountOffshore')),
      vol_discount_applicable   = NVL(JSON_VALUE(l_body, '$.volDiscountApplicable'),  'No'),
      discount_frequency        = JSON_VALUE(l_body, '$.discountFrequency'),
      vol_discount_type         = NVL(JSON_VALUE(l_body, '$.volDiscountType'),        'Flat Rate'),
      vol_flat_discount         = TO_NUMBER(JSON_VALUE(l_body, '$.volFlatDiscount')),
      capped_hours_onsite       = TO_NUMBER(JSON_VALUE(l_body, '$.cappedHoursOnsite')),
      capped_hours_offshore     = TO_NUMBER(JSON_VALUE(l_body, '$.cappedHoursOffshore')),
      billing_cap_period        = JSON_VALUE(l_body, '$.billingCapPeriod'),
      billing_cap_day_amt       = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapDayAmt')),
      billing_cap_week_amt      = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapWeekAmt')),
      billing_cap_fortnight_amt = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapFortnightAmt')),
      billing_cap_month_amt     = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapMonthAmt')),
      billing_cap_year_amt      = TO_NUMBER(JSON_VALUE(l_body, '$.billingCapYearAmt')),
      overtime_applicable       = NVL(JSON_VALUE(l_body, '$.overtimeApplicable'),     'No'),
      shift_applicable          = NVL(JSON_VALUE(l_body, '$.shiftApplicable'),         'No'),
      leave_loss_coverage       = NVL(JSON_VALUE(l_body, '$.leaveLossCoverage'),       'No'),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHERE rate_card_id = :id;
  ELSE
    INSERT INTO oc_rc_info (
      rate_card_id, flat_discount_onsite, flat_discount_offshore,
      vol_discount_applicable, discount_frequency, vol_discount_type, vol_flat_discount,
      capped_hours_onsite, capped_hours_offshore,
      billing_cap_period, billing_cap_day_amt, billing_cap_week_amt,
      billing_cap_fortnight_amt, billing_cap_month_amt, billing_cap_year_amt,
      overtime_applicable, shift_applicable, leave_loss_coverage, created_by
    ) VALUES (
      :id,
      TO_NUMBER(JSON_VALUE(l_body, '$.flatDiscountOnsite')),
      TO_NUMBER(JSON_VALUE(l_body, '$.flatDiscountOffshore')),
      NVL(JSON_VALUE(l_body, '$.volDiscountApplicable'),  'No'),
      JSON_VALUE(l_body, '$.discountFrequency'),
      NVL(JSON_VALUE(l_body, '$.volDiscountType'),        'Flat Rate'),
      TO_NUMBER(JSON_VALUE(l_body, '$.volFlatDiscount')),
      TO_NUMBER(JSON_VALUE(l_body, '$.cappedHoursOnsite')),
      TO_NUMBER(JSON_VALUE(l_body, '$.cappedHoursOffshore')),
      JSON_VALUE(l_body, '$.billingCapPeriod'),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapDayAmt')),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapWeekAmt')),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapFortnightAmt')),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapMonthAmt')),
      TO_NUMBER(JSON_VALUE(l_body, '$.billingCapYearAmt')),
      NVL(JSON_VALUE(l_body, '$.overtimeApplicable'),     'No'),
      NVL(JSON_VALUE(l_body, '$.shiftApplicable'),        'No'),
      NVL(JSON_VALUE(l_body, '$.leaveLossCoverage'),      'No'),
      l_user
    );
  END IF;

  -- Replace COLA entries
  DELETE FROM oc_rc_cola WHERE rate_card_id = :id;
  INSERT INTO oc_rc_cola (rate_card_id, country, cola_pct, description, from_date, to_date, created_by)
  SELECT :id, country, cola_pct, description,
         TO_DATE(from_date, 'YYYY-MM-DD'),
         CASE WHEN to_date IS NOT NULL THEN TO_DATE(to_date, 'YYYY-MM-DD') END,
         l_user
  FROM JSON_TABLE(l_body, '$.colaEntries[*]' COLUMNS (
    country     VARCHAR2(50)  PATH '$.country',
    cola_pct    NUMBER        PATH '$.colaPercent',
    description VARCHAR2(500) PATH '$.description',
    from_date   VARCHAR2(20)  PATH '$.fromDate',
    to_date     VARCHAR2(20)  PATH '$.toDate'
  ))
  WHERE country IS NOT NULL AND cola_pct IS NOT NULL AND from_date IS NOT NULL;

  -- Replace discount slabs
  DELETE FROM oc_rc_discount WHERE rate_card_id = :id;
  INSERT INTO oc_rc_discount (rate_card_id, slab_no, revenue_from, revenue_to, discount_pct, created_by)
  SELECT :id, ROW_NUMBER() OVER (ORDER BY revenue_from), revenue_from, revenue_to, discount_pct, l_user
  FROM JSON_TABLE(l_body, '$.volSlabEntries[*]' COLUMNS (
    revenue_from NUMBER PATH '$.revenueFrom',
    revenue_to   NUMBER PATH '$.revenueTo',
    discount_pct NUMBER PATH '$.discountPct'
  ))
  WHERE revenue_from IS NOT NULL AND discount_pct IS NOT NULL;

  COMMIT;
  OWA_UTIL.MIME_HEADER('application/json', TRUE);
  :status_code := 200;
  HTP.P('{"status":"saved"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ── GET /oc/ratecards/:id/billable-hours ─────────────────────
-- getUomBillableHours: per-RC billable hours (oc_rc_uom_billable)
--
-- 2026-07-11: this handler previously read from oc_billable_hours (a GLOBAL
-- table keyed only by country+uom, shared across every rate card with the
-- same UOM) instead of oc_rc_uom_billable (the rate-card-specific override
-- table every other part of the app expects — see 08_ords_est_rc_bill_rate_lookup.sql,
-- 07_ords_rc_labor_lines_sync.sql, 45_ords_recompute_labor_bill_rates.sql).
-- Because ORDS.DEFINE_HANDLER replaces whichever handler ran last, if this
-- file ran after cumulative_scripts/05_ords.sql's correct version, it silently
-- put the wrong (global, non-RC-scoped) handler back in charge — one RC's
-- saved hours would then overwrite every other RC's using the same UOM.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/billable-hours');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id/billable-hours', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country, billable_hours
        FROM oc_rc_uom_billable
       WHERE rate_card_id = :id
       ORDER BY country
    ]');
  COMMIT;
END;
/

-- ── POST /oc/ratecards/:id/billable-hours ─────────────────────
-- saveUomBillableHours: replace per-RC billable hours (oc_rc_uom_billable)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/billable-hours', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body VARCHAR2(32767) := :body_text;
  l_user VARCHAR2(100)  := NVL(JSON_VALUE(l_body, '$.createdBy'), 'VBCS_USER');
BEGIN
  DELETE FROM oc_rc_uom_billable WHERE rate_card_id = :id;

  INSERT INTO oc_rc_uom_billable (rate_card_id, country, billable_hours, created_by)
  SELECT :id, j.country, j.billable_hours, l_user
    FROM JSON_TABLE(l_body, '$.entries[*]' COLUMNS (
      country        VARCHAR2(50) PATH '$.country',
      billable_hours NUMBER       PATH '$.billableHours'
    )) j
   WHERE j.country IS NOT NULL AND j.billable_hours > 0;

  COMMIT;
  HTP.P('{"status":"ok"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
~');
  COMMIT;
END;
/

PROMPT >> models/volume/02_ords.sql complete.
