--==============================================================
-- features/labor_rates_all_models/03_ords_rc_labor_lines_all_models.sql
-- O2C Platform — Rate Card ORDS: Labour Line handlers for all models
--
-- Replaces the existing oc.ratecard labour-line handlers which
-- guarded against REVENUE_MODEL != 'Labor / T&M'.
-- After this script, labour lines can be created, updated, and
-- deleted on any rate card regardless of model.
--
-- Handlers replaced (module: oc.ratecard):
--   GET  :id/labor-lines
--   POST :id/labor-lines/upsert
--   DELETE :id/labor-lines/:line_id
--
-- Depends on: core/02_rate_card_header.sql, models/tm/03_labor_lines.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ORDS.DEFINE_HANDLER upserts (replaces if already exists) — no explicit delete needed.


-- ================================================================
-- GET /oc/ratecards/:id/labor-lines
-- Returns all active labour lines for the rate card.
-- No model restriction — available for all four models.
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/labor-lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard', p_pattern => ':id/labor-lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ll.line_id,
             ll.rate_card_id,
             ll.line_no,
             ll.role_catalogue_id,
             rc.role_name                                     AS catalogue_role_name,
             rc.band_grade                                    AS catalogue_band_grade,
             ll.role_name,
             ll.band_grade,
             ll.country,
             ll.uom,
             ll.uom_bill_rate,
             ll.bill_rate_per_hour,
             TO_CHAR(ll.effective_start_date, 'YYYY-MM-DD')  AS effective_start_date,
             TO_CHAR(ll.effective_end_date,   'YYYY-MM-DD')  AS effective_end_date,
             NVL(bh.billable_hours, 0)                        AS uom_billable_hours,
             TO_CHAR(ll.created_on,           'YYYY-MM-DD')  AS created_on,
             ll.created_by
        FROM oc_rc_labor_line    ll
        LEFT JOIN oc_role_catalogue rc ON ll.role_catalogue_id = rc.role_id
        LEFT JOIN oc_billable_hours bh ON bh.country           = ll.country
                                      AND bh.uom              = ll.uom
                                      AND bh.status           = 'Active'
       WHERE ll.rate_card_id = :id
       ORDER BY ll.line_no
    ]');
  COMMIT;
END;
/


-- ================================================================
-- POST /oc/ratecards/:id/labor-lines/upsert
-- Create or update labour lines for any rate card model.
-- Body: {"user":"...", "lines":[{
--   lineId, lineNo, roleCatalogueId, roleName, bandGrade,
--   country, uom, uomBillRate,
--   effectiveStartDate, effectiveEndDate},...]}
--
-- Bill rate per hour is derived server-side from:
--   uom_bill_rate / billable_hours, where billable_hours prefers the
--   rate-card-specific override (oc_rc_uom_billable) over the global
--   default (oc_billable_hours(country, uom)) — see recompute-labor-rates.
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard', p_pattern => ':id/labor-lines/upsert');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard', p_pattern => ':id/labor-lines/upsert', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body      CLOB          := :body_text;
  l_user      VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_next_no   NUMBER;
  l_cnt       NUMBER        := 0;
  v_bh        NUMBER;
  v_bph       NUMBER;
BEGIN
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_id              NUMBER        PATH '$.lineId',
        line_no              NUMBER        PATH '$.lineNo',
        role_catalogue_id    NUMBER        PATH '$.roleCatalogueId',
        role_name            VARCHAR2(200) PATH '$.roleName',
        band_grade           VARCHAR2(100) PATH '$.bandGrade',
        country              VARCHAR2(50)  PATH '$.country',
        uom                  VARCHAR2(30)  PATH '$.uom',
        uom_bill_rate        NUMBER        PATH '$.uomBillRate',
        effective_start_date VARCHAR2(10)  PATH '$.effectiveStartDate',
        effective_end_date   VARCHAR2(10)  PATH '$.effectiveEndDate'
      )) jt
  ) LOOP
    -- Resolve line_no: prefer line_id (PK) over client-sent line_no
    IF rec.line_id IS NOT NULL THEN
      BEGIN
        SELECT line_no INTO l_next_no
          FROM oc_rc_labor_line
         WHERE line_id = rec.line_id AND rate_card_id = :id;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_next_no := NULL; END;
    END IF;
    IF l_next_no IS NULL THEN
      IF rec.line_no IS NULL THEN
        SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
          FROM oc_rc_labor_line WHERE rate_card_id = :id;
      ELSE
        l_next_no := rec.line_no;
      END IF;
    END IF;

    -- Derive bill_rate_per_hour from UOM billable hours. Mirrors
    -- 45_ords_recompute_labor_bill_rates.sql: rate-card-specific override
    -- (oc_rc_uom_billable) takes priority over the global default
    -- (oc_billable_hours) so a newly-saved line never disagrees with what
    -- the UOM Billable Hours page has configured for this rate card.
    v_bh  := NULL;
    v_bph := NULL;
    BEGIN
      SELECT billable_hours INTO v_bh
        FROM oc_rc_uom_billable
       WHERE rate_card_id   = :id
         AND LOWER(country) = LOWER(rec.country)
         AND ROWNUM         = 1;
    EXCEPTION WHEN NO_DATA_FOUND THEN v_bh := NULL; END;

    IF v_bh IS NULL THEN
      BEGIN
        SELECT NVL(billable_hours, 0)
          INTO v_bh
          FROM oc_billable_hours
         WHERE country = rec.country
           AND uom     = rec.uom
           AND status  = 'Active'
           AND ROWNUM  = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_bh := NULL; END;
    END IF;

    IF NVL(v_bh, 0) > 0 THEN
      v_bph := ROUND(rec.uom_bill_rate / v_bh, 4);
    END IF;

    MERGE INTO oc_rc_labor_line dest
    USING (SELECT :id AS rate_card_id, l_next_no AS line_no FROM DUAL) src
    ON (dest.rate_card_id = src.rate_card_id AND dest.line_no = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      role_catalogue_id    = NVL(rec.role_catalogue_id,    dest.role_catalogue_id),
      role_name            = NVL(rec.role_name,            dest.role_name),
      band_grade           = rec.band_grade,
      country              = NVL(rec.country,              dest.country),
      uom                  = NVL(rec.uom,                  dest.uom),
      uom_bill_rate        = NVL(rec.uom_bill_rate,        dest.uom_bill_rate),
      bill_rate_per_hour   = NVL(v_bph,                    dest.bill_rate_per_hour),
      effective_start_date = NVL(TO_DATE(rec.effective_start_date,'YYYY-MM-DD'), dest.effective_start_date),
      effective_end_date   = TO_DATE(rec.effective_end_date,'YYYY-MM-DD'),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      rate_card_id, line_no, role_catalogue_id, role_name, band_grade,
      country, uom, uom_bill_rate, bill_rate_per_hour,
      effective_start_date, effective_end_date, created_by
    ) VALUES (
      :id, l_next_no, rec.role_catalogue_id,
      NVL(rec.role_name, (SELECT role_name FROM oc_role_catalogue WHERE role_id = rec.role_catalogue_id)),
      rec.band_grade,
      rec.country, rec.uom, rec.uom_bill_rate, v_bph,
      TO_DATE(rec.effective_start_date,'YYYY-MM-DD'),
      TO_DATE(rec.effective_end_date,  'YYYY-MM-DD'),
      l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;
  COMMIT;
  :status_code := 201;
  HTP.P('{"upserted":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/


-- ================================================================
-- DELETE /oc/ratecards/:id/labor-lines/:line_id
-- Hard-delete a labour line from the rate card.
-- Only allowed while rate card is in Draft status.
-- ================================================================
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard',
    p_pattern => ':id/labor-lines/:line_id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/labor-lines/:line_id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'~
DECLARE
  v_status  oc_rate_card.status%TYPE;
  v_ref_cnt NUMBER;
BEGIN
  SELECT status INTO v_status FROM oc_rate_card WHERE rate_card_id = :id;
  IF v_status != 'Draft' THEN
    :status_code := 400;
    HTP.P('{"error":"Labour lines can only be deleted while rate card is in Draft status"}');
    RETURN;
  END IF;

  -- Refuse with a clear message instead of letting FK_OC_ERLS_LABOR_LINE
  -- raise a raw ORA-02292 if an estimation's Resource Loading still uses
  -- this line.
  SELECT COUNT(*) INTO v_ref_cnt
    FROM oc_est_rls_line WHERE rc_labor_line_id = :line_id;
  IF v_ref_cnt > 0 THEN
    :status_code := 400;
    HTP.P('{"error":"This labour line is in use by ' || v_ref_cnt ||
          ' estimation resource(s) and cannot be deleted."}');
    RETURN;
  END IF;

  DELETE FROM oc_rc_labor_line
   WHERE line_id = :line_id AND rate_card_id = :id;

  IF SQL%ROWCOUNT = 0 THEN
    :status_code := 404;
    HTP.P('{"error":"Labour line not found"}');
  ELSE
    COMMIT;
    HTP.P('{"status":"deleted"}');
  END IF;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 03_ords_rc_labor_lines_all_models.sql complete.
