--==============================================================
-- features/labor_rates_all_models/07_ords_rc_labor_lines_sync.sql
-- O2C Platform — Rate Card ORDS: Labour Line sync endpoint
--
-- Adds POST :id/labor-lines/sync handler under oc.ratecard.
--
-- Accepts roleName (string) and resolves role_catalogue_id
-- from oc_role_catalogue — the UI never needs to send a numeric ID.
--
-- Full-replace sync:
--   1. Deletes labour lines for this rate card whose line_id is
--      NOT in the submitted set (handles UI-side deletes) — EXCEPT
--      lines still referenced by a live estimation's Resource Loading
--      (oc_est_rls_line.rc_labor_line_id), which are skipped rather
--      than deleted (would otherwise raise ORA-02292 and abort the
--      whole save, even for edits unrelated to labour rates).
--   2. Upserts all submitted lines (INSERT or UPDATE by line_id).
--
-- Called from saveRateCardChain.js when saving a Volume / Capacity
-- / Milestone rate card.  T&M labour lines continue to be managed
-- inline by the createRateCard / updateRateCard handlers.
--
-- Depends on: 03_ords_rc_labor_lines_all_models.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.ratecard',
    p_pattern => ':id/labor-lines/sync');
  ORDS.DEFINE_HANDLER(
    p_module_name   => 'oc.ratecard',
    p_pattern       => ':id/labor-lines/sync', p_method => 'POST',
    p_source_type   => ORDS.source_type_plsql,
    p_mimes_allowed => 'application/json',
    p_source => q'~
DECLARE
  l_body    CLOB          := :body_text;
  l_user    VARCHAR2(100) := NVL(JSON_VALUE(l_body,'$.user'),'system');
  l_next_no NUMBER;
  l_cnt     NUMBER := 0;
  v_rc_id   NUMBER := :id;
  v_status  oc_rate_card.status%TYPE;
  v_role_id   NUMBER;
  v_role_name VARCHAR2(200);
  v_bh        NUMBER;
  v_bph       NUMBER;
BEGIN
  -- Verify rate card exists
  BEGIN
    SELECT status INTO v_status FROM oc_rate_card WHERE rate_card_id = v_rc_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    :status_code := 404;
    HTP.P('{"error":"Rate card not found"}');
    RETURN;
  END;

  -- [1] Delete orphan lines: lines in DB whose line_id is NOT in the submitted lineId set.
  --     Lines submitted with lineId=null (new lines) are excluded from the IN set,
  --     so only the explicitly-submitted existing line_ids are preserved.
  --     When the submitted lineId set is empty, all DB lines are deleted (full clear).
  --     EXCLUDES lines still referenced by a live estimation's Resource Loading
  --     (oc_est_rls_line.rc_labor_line_id) — deleting one of those violates
  --     FK_OC_ERLS_LABOR_LINE (ORA-02292) and used to abort the entire sync (and
  --     therefore the whole RC save, even when the user was only editing an
  --     unrelated tab like Milestones). Skip them instead; they get cleaned up
  --     naturally once no estimation references them anymore.
  DELETE FROM oc_rc_labor_line
   WHERE rate_card_id = v_rc_id
     AND line_id NOT IN (
           SELECT j.line_id_val
             FROM JSON_TABLE(l_body, '$.lines[*]'
                    COLUMNS (line_id_val NUMBER PATH '$.lineId')) j
            WHERE j.line_id_val IS NOT NULL
         )
     AND line_id NOT IN (
           SELECT rc_labor_line_id FROM oc_est_rls_line WHERE rc_labor_line_id IS NOT NULL
         );

  -- [2] Upsert submitted lines
  FOR rec IN (
    SELECT jt.*
      FROM JSON_TABLE(l_body, '$.lines[*]' COLUMNS (
        line_id              NUMBER        PATH '$.lineId',
        role_catalogue_id    NUMBER        PATH '$.roleCatalogueId',
        role_name            VARCHAR2(200) PATH '$.roleName',
        country              VARCHAR2(50)  PATH '$.country',
        uom                  VARCHAR2(30)  PATH '$.uom',
        uom_bill_rate        NUMBER        PATH '$.uomBillRate',
        effective_start_date VARCHAR2(10)  PATH '$.effectiveStartDate',
        effective_end_date   VARCHAR2(10)  PATH '$.effectiveEndDate'
      )) jt
  ) LOOP
    -- Use explicit roleCatalogueId if provided; fall back to name lookup
    v_role_id := rec.role_catalogue_id;
    IF v_role_id IS NULL AND rec.role_name IS NOT NULL THEN
      BEGIN
        SELECT role_id INTO v_role_id
          FROM oc_role_catalogue
         WHERE role_name = rec.role_name
           AND status    = 'Active'
           AND ROWNUM    = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_role_id := NULL; END;
    END IF;

    -- role_name is NOT NULL on oc_rc_labor_line. The UI sometimes submits
    -- roleCatalogueId with an empty roleName (e.g. when a role is picked
    -- from the catalogue picker without re-typing the name) — resolve it
    -- from the catalogue so the insert/update never sends '' (== NULL).
    v_role_name := rec.role_name;
    IF v_role_name IS NULL AND v_role_id IS NOT NULL THEN
      BEGIN
        SELECT role_name INTO v_role_name
          FROM oc_role_catalogue WHERE role_id = v_role_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_role_name := NULL; END;
    END IF;

    -- Derive bill_rate_per_hour: rate-card-specific hours first, then global max effective_from
    v_bh  := NULL; v_bph := NULL;
    IF rec.uom_bill_rate IS NOT NULL AND rec.country IS NOT NULL AND rec.uom IS NOT NULL THEN
      -- Step 1: rate-card-specific override (oc_rc_uom_billable)
      BEGIN
        SELECT billable_hours INTO v_bh
          FROM oc_rc_uom_billable
         WHERE rate_card_id   = v_rc_id
           AND LOWER(country) = LOWER(rec.country)
           AND ROWNUM         = 1;
      EXCEPTION WHEN NO_DATA_FOUND THEN v_bh := NULL; END;
      -- Step 2: global fallback — most-recent active row for this country+uom
      IF v_bh IS NULL THEN
        BEGIN
          SELECT billable_hours INTO v_bh
            FROM oc_billable_hours
           WHERE LOWER(country) = LOWER(rec.country)
             AND LOWER(uom)     = LOWER(rec.uom)
             AND status         = 'Active'
             AND effective_from = (
                   SELECT MAX(effective_from)
                     FROM oc_billable_hours
                    WHERE LOWER(country) = LOWER(rec.country)
                      AND LOWER(uom)     = LOWER(rec.uom)
                      AND status         = 'Active'
                 );
        EXCEPTION WHEN NO_DATA_FOUND THEN v_bh := NULL; END;
      END IF;
      IF NVL(v_bh, 0) > 0 THEN
        v_bph := ROUND(rec.uom_bill_rate / v_bh, 4);
      END IF;
    END IF;

    -- Resolve line_no for MERGE key
    l_next_no := NULL;
    IF rec.line_id IS NOT NULL THEN
      BEGIN
        SELECT line_no INTO l_next_no
          FROM oc_rc_labor_line
         WHERE line_id = rec.line_id AND rate_card_id = v_rc_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN l_next_no := NULL; END;
    END IF;
    IF l_next_no IS NULL THEN
      SELECT NVL(MAX(line_no), 0) + 1 INTO l_next_no
        FROM oc_rc_labor_line WHERE rate_card_id = v_rc_id;
    END IF;

    MERGE INTO oc_rc_labor_line dest
    USING (SELECT v_rc_id AS rate_card_id, l_next_no AS line_no FROM DUAL) src
    ON (dest.rate_card_id = src.rate_card_id AND dest.line_no = src.line_no)
    WHEN MATCHED THEN UPDATE SET
      role_catalogue_id    = NVL(v_role_id,         dest.role_catalogue_id),
      role_name            = NVL(v_role_name,       dest.role_name),
      country              = NVL(rec.country,        dest.country),
      uom                  = NVL(rec.uom,            dest.uom),
      uom_bill_rate        = NVL(rec.uom_bill_rate,  dest.uom_bill_rate),
      bill_rate_per_hour   = NVL(v_bph,              dest.bill_rate_per_hour),
      effective_start_date = NVL(TO_DATE(rec.effective_start_date,'YYYY-MM-DD'), dest.effective_start_date),
      effective_end_date   = TO_DATE(rec.effective_end_date,'YYYY-MM-DD'),
      updated_by = l_user, updated_on = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT (
      rate_card_id, line_no, role_catalogue_id, role_name,
      country, uom, uom_bill_rate, bill_rate_per_hour,
      effective_start_date, effective_end_date, created_by
    ) VALUES (
      v_rc_id, l_next_no, v_role_id, v_role_name,
      rec.country, rec.uom, rec.uom_bill_rate, v_bph,
      TO_DATE(rec.effective_start_date,'YYYY-MM-DD'),
      TO_DATE(rec.effective_end_date,  'YYYY-MM-DD'),
      l_user
    );
    l_cnt := l_cnt + 1;
  END LOOP;

  COMMIT;
  HTP.P('{"synced":' || l_cnt || '}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ~');
  COMMIT;
END;
/

PROMPT >> 07_ords_rc_labor_lines_sync.sql complete.
