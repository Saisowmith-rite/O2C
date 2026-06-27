--==============================================================
-- migrations/38_country_location_map.sql
-- O2C Platform — Country -> Onsite/Offshore mapping
--
-- Stores the relation "which countries are Offshore". Anything NOT
-- flagged Offshore resolves to Onsite (the default), so newly added
-- countries need no maintenance.
--
-- Adds:
--   * OC_COUNTRY_LOCATION_MAP  — one row per mapped country
--       (country_id UNIQUE, location_type in 'Onsite'/'Offshore').
--   * V_OC_COUNTRY_LOCATION    — resolves EVERY active country to a
--       location_type (LEFT JOIN + COALESCE default 'Onsite').
--   * OC_TIMESHEET_HEADER.LOCATION_TYPE column + a BEFORE INSERT
--       trigger that derives it from the allocation's country, so the
--       timesheet can pick capped_hours_onsite vs capped_hours_offshore.
--   * ORDS:  GET  oc/lov/country-locations           (list + resolved type)
--            PUT  oc/masters/country-locations/:country_id  (upsert mapping)
--
-- Seed: India ('IND') = Offshore. Adjust OFFSHORE list below as needed.
--
-- Idempotent: -955 (table/index exists), -1430 (column exists),
-- -2264/-2261 (constraint exists) guards. Safe to re-run.
-- Depends on: core/01 (oc_country), accrual/02 (oc_resource_allocation),
--             accrual/04 (oc_timesheet_header), core/ords/01 (ORDS enable).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/8] OC_COUNTRY_LOCATION_MAP — table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_country_location_map (
      MAP_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      COUNTRY_ID     NUMBER        NOT NULL,
      LOCATION_TYPE  VARCHAR2(20)  NOT NULL,
      STATUS         VARCHAR2(20)  DEFAULT 'Active' NOT NULL,
      CREATED_BY     VARCHAR2(100) NOT NULL,
      CREATED_ON     TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY     VARCHAR2(100),
      UPDATED_ON     TIMESTAMP,
      CONSTRAINT uk_oc_clm_country UNIQUE (country_id),
      CONSTRAINT chk_oc_clm_type   CHECK (location_type IN ('Onsite','Offshore')),
      CONSTRAINT chk_oc_clm_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT fk_oc_clm_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id)
    )]';
  DBMS_OUTPUT.PUT_LINE('OC_COUNTRY_LOCATION_MAP created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('OC_COUNTRY_LOCATION_MAP already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

PROMPT ============================================================
PROMPT [2/8] OC_COUNTRY_LOCATION_MAP — audit trigger
PROMPT ============================================================

CREATE OR REPLACE TRIGGER trg_oc_clm_audit
BEFORE INSERT OR UPDATE ON oc_country_location_map
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    :NEW.created_on := NVL(:NEW.created_on, SYSTIMESTAMP);
  ELSE
    :NEW.updated_on := SYSTIMESTAMP;
    :NEW.created_on := :OLD.created_on;
    :NEW.created_by := :OLD.created_by;
  END IF;
END;
/

PROMPT ============================================================
PROMPT [3/8] Seed offshore countries (India). Rest default to Onsite.
PROMPT ============================================================

-- Flag the Offshore countries here by country_code. Everything else
-- resolves to Onsite automatically via V_OC_COUNTRY_LOCATION.
MERGE INTO oc_country_location_map m
USING (
  SELECT ct.country_id, 'Offshore' AS location_type
    FROM oc_country ct
   WHERE ct.country_code IN ('IND')
) s
ON (m.country_id = s.country_id)
WHEN MATCHED THEN
  UPDATE SET m.location_type = s.location_type,
             m.status        = 'Active',
             m.updated_by    = 'SEED'
WHEN NOT MATCHED THEN
  INSERT (country_id, location_type, status, created_by)
  VALUES (s.country_id, s.location_type, 'Active', 'SEED');
COMMIT;

PROMPT ============================================================
PROMPT [4/8] V_OC_COUNTRY_LOCATION — resolve every country to a type
PROMPT ============================================================

CREATE OR REPLACE VIEW v_oc_country_location AS
SELECT ct.country_id,
       ct.country_name,
       ct.country_code,
       ct.continent,
       NVL(m.location_type, 'Onsite') AS location_type
  FROM oc_country ct
  LEFT JOIN oc_country_location_map m
    ON m.country_id = ct.country_id
   AND m.status = 'Active'
 WHERE ct.status = 'Active';
/

PROMPT ============================================================
PROMPT [5/8] OC_TIMESHEET_HEADER.LOCATION_TYPE column
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE
    'ALTER TABLE oc_timesheet_header ADD (location_type VARCHAR2(20))';
  DBMS_OUTPUT.PUT_LINE('Added oc_timesheet_header.location_type.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('oc_timesheet_header.location_type already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

-- Derive location_type on insert from the allocation's country, defaulting
-- to Onsite. Fires only when not supplied, so an explicit payload value wins.
CREATE OR REPLACE TRIGGER trg_oc_tsh_location
BEFORE INSERT ON oc_timesheet_header
FOR EACH ROW
WHEN (NEW.location_type IS NULL)
BEGIN
  BEGIN
    SELECT NVL(m.location_type, 'Onsite')
      INTO :NEW.location_type
      FROM oc_resource_allocation ra
      LEFT JOIN oc_country_location_map m
        ON m.country_id = ra.country_id
       AND m.status = 'Active'
     WHERE ra.allocation_id = :NEW.allocation_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    :NEW.location_type := 'Onsite';
  END;
END;
/

-- Backfill existing timesheet rows from their allocation's country.
UPDATE oc_timesheet_header h
   SET h.location_type = (
        SELECT NVL(m.location_type, 'Onsite')
          FROM oc_resource_allocation ra
          LEFT JOIN oc_country_location_map m
            ON m.country_id = ra.country_id
           AND m.status = 'Active'
         WHERE ra.allocation_id = h.allocation_id)
 WHERE h.location_type IS NULL;
COMMIT;

PROMPT ============================================================
PROMPT [6/8] ORDS — GET oc/lov/country-locations
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.lov', p_pattern => 'country-locations');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'country-locations',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT country_id, country_name, country_code, continent, location_type
        FROM v_oc_country_location
       ORDER BY UPPER(country_name)
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET oc/lov/country-locations defined.');
END;
/

PROMPT ============================================================
PROMPT [7/8] ORDS — PUT oc/masters/country-locations/:country_id (upsert)
PROMPT ============================================================

BEGIN
  BEGIN
    ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.masters', p_pattern => 'country-locations/:country_id');
  EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.masters', p_pattern => 'country-locations/:country_id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql, p_mimes_allowed => 'application/json',
    p_source => q'[
DECLARE
  l_body     CLOB         := :body_text;
  l_type     VARCHAR2(20) := JSON_VALUE(l_body,'$.locationType');
  l_status   VARCHAR2(20) := NVL(JSON_VALUE(l_body,'$.status'),'Active');
  l_by       VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
BEGIN
  IF l_type NOT IN ('Onsite','Offshore') THEN
    :status_code := 400;
    HTP.P('{"error":"locationType must be Onsite or Offshore"}');
    RETURN;
  END IF;
  MERGE INTO oc_country_location_map m
  USING (SELECT :country_id AS country_id FROM dual) s
  ON (m.country_id = s.country_id)
  WHEN MATCHED THEN
    UPDATE SET m.location_type = l_type, m.status = l_status,
               m.updated_by = l_by
  WHEN NOT MATCHED THEN
    INSERT (country_id, location_type, status, created_by)
    VALUES (s.country_id, l_type, l_status, l_by);
  COMMIT;
  :status_code := 200;
  HTP.P('{"countryId":' || :country_id || ',"locationType":"' || l_type || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK; :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('PUT oc/masters/country-locations/:country_id defined.');
END;
/

PROMPT ============================================================
PROMPT [8/8] ORDS — expose location_type on the timesheet GET
PROMPT ============================================================

-- Re-define GET timesheet/:projectId/:year/:month to surface location_type
-- (last re-defined in migrations/37 to add last_synced_on; keep both).
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_header_id, project_id, allocation_id, employee_id, employee_name,
             billing_status, period_year, period_month, working_days, cap_type, cap_hours,
             leave_hours, billable_hours, non_billable_hours, total_hours, client_role,
             bill_rate_per_hr, revenue, status, location_type,
             TO_CHAR(NVL(updated_on, created_on), 'YYYY-MM-DD"T"HH24:MI:SS') AS last_synced_on
        FROM oc_timesheet_header
       WHERE project_id = :projectId AND period_year = :year AND period_month = :month
       ORDER BY employee_name
    ]');
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET timesheet/:projectId/:year/:month re-defined (with location_type).');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/38_country_location_map complete.
PROMPT ============================================================
