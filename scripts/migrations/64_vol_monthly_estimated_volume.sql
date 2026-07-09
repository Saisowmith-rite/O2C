--==============================================================
-- migrations/64_vol_monthly_estimated_volume.sql
-- O2C Platform — persist the typed uniform volume on Volume estimation lines
--
-- The Volume Revenue Estimation list shows one "Monthly Estimated Volume"
-- input per line. Users type a uniform volume there (applied to every month)
-- and may then customise individual months in the detail view. Requirement:
-- the list must keep displaying the TYPED value (e.g. 4000) — not a derived
-- average — across Back navigation, Save Volumes, page reloads, browser
-- sessions and users. The months themselves keep their own values.
--
-- Adds OC_EST_VOL_LINE.MONTHLY_ESTIMATED_VOLUME (display metadata only — the
-- billing engine and P&L keep reading OC_EST_VOL_MONTHLY) and carries it
-- through:
--   POST :id/vol-lines/upsert  — accepts lines[*].monthlyEstimatedVolume; the
--                                column is only written when the key is present
--                                in the payload (explicit null clears it), so
--                                legacy payloads leave it untouched
--   GET  :id/vol-lines         — returns monthly_estimated_volume
--   GET  :id/vol-monthly       — returns monthly_estimated_volume on every row
--                                (the Volume page loads volumes only through this)
--
-- Idempotent: ALTER swallows ORA-01430; ORDS.DEFINE_HANDLER replaces in place.
-- Depends on: oc_est_vol_line, oc.estimation ORDS module (models/estimation/09).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT [1/4] ALTER oc_est_vol_line ADD monthly_estimated_volume
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_est_vol_line ADD (monthly_estimated_volume NUMBER(18,4))';
  DBMS_OUTPUT.PUT_LINE('Added oc_est_vol_line.monthly_estimated_volume.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_vol_line.monthly_estimated_volume already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT [2/4] GET :id/vol-lines — include monthly_estimated_volume
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT v.line_id, v.estimation_id, v.line_no,
             v.item_id, ci.item_name,
             v.unit_id, cu.unit_name,
             v.rate_card_line_id,
             v.monthly_estimated_volume,
             rcl.rate_type, rcl.baseline_volume, rcl.rate AS flat_rate,
             rcl.fixed_amount, rcl.deadband_applicable, rcl.deadband_type,
             v.is_active
        FROM oc_est_vol_line    v
        LEFT JOIN oc_catalogue_item ci  ON v.item_id          = ci.item_id
        LEFT JOIN oc_catalogue_unit cu  ON v.unit_id          = cu.unit_id
        LEFT JOIN oc_rc_vol_line    rcl ON v.rate_card_line_id = rcl.line_id
       WHERE v.estimation_id = :id AND v.is_active = 'Y'
       ORDER BY v.line_no
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-lines redefined with monthly_estimated_volume.');
END;
/

PROMPT [3/4] POST :id/vol-lines/upsert — accept lines[*].monthlyEstimatedVolume
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-lines/upsert');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.estimation',
    p_pattern       => ':id/vol-lines/upsert', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body CLOB   := :body_text;
  l_user VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_cnt  NUMBER := 0;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_no           NUMBER PATH '$.lineNo',
        item_id           NUMBER PATH '$.itemId',
        unit_id           NUMBER PATH '$.unitId',
        rate_card_line_id NUMBER PATH '$.rateCardLineId',
        monthly_est_vol   NUMBER PATH '$.monthlyEstimatedVolume',
        has_mev           VARCHAR2(5) EXISTS PATH '$.monthlyEstimatedVolume'
      )) jt
  ) LOOP
    MERGE INTO oc_est_vol_line dest
    USING (SELECT :id AS estimation_id, rec.line_no AS ln FROM DUAL) src
    ON (dest.estimation_id = src.estimation_id AND dest.line_no = src.ln)
    WHEN MATCHED THEN UPDATE SET
      item_id           = NVL(rec.item_id,           dest.item_id),
      unit_id           = NVL(rec.unit_id,           dest.unit_id),
      rate_card_line_id = NVL(rec.rate_card_line_id, dest.rate_card_line_id),
      -- written only when the key is present: explicit null clears the value,
      -- payloads that omit monthlyEstimatedVolume leave the stored value untouched
      monthly_estimated_volume = CASE WHEN rec.has_mev = 'true'
                                      THEN rec.monthly_est_vol
                                      ELSE dest.monthly_estimated_volume END,
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      estimation_id, line_no, item_id, unit_id, rate_card_line_id,
      monthly_estimated_volume, created_by
    ) VALUES (
      :id, rec.line_no, rec.item_id, rec.unit_id, rec.rate_card_line_id,
      rec.monthly_est_vol, l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT; :status_code := 201; HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST :id/vol-lines/upsert redefined with monthlyEstimatedVolume.');
END;
/

PROMPT [4/4] GET :id/vol-monthly — include monthly_estimated_volume on every row
BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.estimation', p_pattern => ':id/vol-monthly');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.estimation', p_pattern => ':id/vol-monthly', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT vm.monthly_id,
             vm.line_id,
             vl.line_no,
             vl.rate_card_line_id,
             vl.monthly_estimated_volume,
             vm.period_year,
             vm.period_month,
             vm.month_index,
             vm.est_volume,
             vm.est_revenue
        FROM oc_est_vol_monthly vm
        JOIN oc_est_vol_line    vl ON vm.line_id = vl.line_id
       WHERE vl.estimation_id = :id
         AND vl.is_active = 'Y'
       ORDER BY vl.line_no, vm.period_year, vm.period_month
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET :id/vol-monthly redefined with monthly_estimated_volume.');
END;
/

PROMPT ============================================================
PROMPT 64_vol_monthly_estimated_volume.sql applied.
PROMPT   oc_est_vol_line.MONTHLY_ESTIMATED_VOLUME + 3 handler updates
PROMPT ============================================================
