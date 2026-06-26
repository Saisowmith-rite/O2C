--==============================================================
-- migrations/27_item_unit_link.sql
-- O2C Platform — Link Catalogue Item to a Unit (exclusive)
--
-- Adds:
--   * OC_CATALOGUE_ITEM.UNIT_ID column + FK -> oc_catalogue_unit
--   * UNIQUE(unit_id) — a unit may be tagged to at most ONE item
--     (NULLs allowed, so pre-existing untagged items are unaffected)
--   * oc.masters catalogue-items POST/PUT extended for unitId + itemGroupingId
--   * oc.lov assignable-units GET — active units NOT tagged to another item
--     (on edit, pass :item_id to keep the item's own current unit selectable)
--
-- Idempotent: -1430 (column exists) / -2275 (fk exists) / -955 (index/uk exists)
--             guards. Safe to re-run.
-- Depends on: 26_item_grouping.sql, core/ords/02-03
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] OC_CATALOGUE_ITEM.UNIT_ID column
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_catalogue_item ADD (unit_id NUMBER)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN NULL; ELSE RAISE; END IF;  -- column already exists
END;
/

PROMPT ============================================================
PROMPT [2/4] FK + UNIQUE (unit exclusive to one item)
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT fk_oc_item_unit
      FOREIGN KEY (unit_id) REFERENCES oc_catalogue_unit(unit_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 THEN NULL; ELSE RAISE; END IF;  -- fk already exists
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT uk_oc_item_unit UNIQUE (unit_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2261, -2264, -955, -1442, -2260) THEN NULL; ELSE RAISE; END IF;  -- uk already exists
END;
/

PROMPT ============================================================
PROMPT [3/4] Extend oc.masters catalogue-items POST/PUT (unitId + itemGroupingId)
PROMPT ============================================================

PROMPT -- POST /oc/masters/catalogue-items
BEGIN
  -- Idempotent redefine: ORDS has no DELETE_HANDLER, and DEFINE_HANDLER raises a
  -- bare "null" error if this handler already exists (e.g. from core 03_ords_masters).
  BEGIN ORDS.DELETE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items');
  ORDS.DEFINE_HANDLER(
    p_module_name=>'oc.masters', p_pattern=>'catalogue-items', p_method=>'POST',
    p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
    p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_catalogue_item (item_name, description, item_grouping_id, unit_id, effective_date, status, created_by)
    VALUES (JSON_VALUE(l_body,'$.itemName'), JSON_VALUE(l_body,'$.description'),
            TO_NUMBER(JSON_VALUE(l_body,'$.itemGroupingId')),
            TO_NUMBER(JSON_VALUE(l_body,'$.unitId')),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'), JSON_VALUE(l_body,'$.createdBy'))
    RETURNING item_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"itemId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
  COMMIT;
END;
/

PROMPT -- PUT /oc/masters/catalogue-items/:item_id
BEGIN
  -- Idempotent redefine: ORDS has no DELETE_HANDLER, and DEFINE_HANDLER raises a
  -- bare "null" error if this handler already exists (e.g. from core 03_ords_masters).
  BEGIN ORDS.DELETE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items/:item_id'); EXCEPTION WHEN OTHERS THEN NULL; END;
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'catalogue-items/:item_id');
  ORDS.DEFINE_HANDLER(
    p_module_name=>'oc.masters', p_pattern=>'catalogue-items/:item_id', p_method=>'PUT',
    p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
    p_source=>q'[
  DECLARE
    l_body        CLOB         := :body_text;
    l_status      VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
    l_item_name   VARCHAR2(150):= JSON_VALUE(l_body,'$.itemName');
    l_desc        VARCHAR2(500):= JSON_VALUE(l_body,'$.description');
    l_grouping_id NUMBER       := TO_NUMBER(JSON_VALUE(l_body,'$.itemGroupingId'));
    l_unit_id     NUMBER       := TO_NUMBER(JSON_VALUE(l_body,'$.unitId'));
    l_has_group   VARCHAR2(1)  := CASE WHEN JSON_EXISTS(l_body,'$.itemGroupingId') THEN 'Y' ELSE 'N' END;
    l_has_unit    VARCHAR2(1)  := CASE WHEN JSON_EXISTS(l_body,'$.unitId') THEN 'Y' ELSE 'N' END;
    l_eff_date    DATE         := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
    l_updated_by  VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_catalogue_item
      SET status      = NVL(l_status, status),
          item_name   = NVL(l_item_name, item_name),
          description  = NVL(l_desc, description),
          item_grouping_id = CASE WHEN l_has_group = 'Y' THEN l_grouping_id ELSE item_grouping_id END,
          unit_id          = CASE WHEN l_has_unit  = 'Y' THEN l_unit_id     ELSE unit_id END,
          effective_date = l_eff_date,
          updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE item_id = :item_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"itemId":' || :item_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
  COMMIT;
END;
/

PROMPT ============================================================
PROMPT [4/4] oc.lov assignable-units (active + not tagged to another item)
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'assignable-units');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'assignable-units',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT u.unit_id, u.unit_name, u.description
        FROM oc_catalogue_unit u
       WHERE u.status = 'Active'
         AND u.unit_id NOT IN (
               SELECT ci.unit_id
                 FROM oc_catalogue_item ci
                WHERE ci.unit_id IS NOT NULL
                  AND (:item_id IS NULL OR ci.item_id <> :item_id)
             )
       ORDER BY UPPER(u.unit_name)
    ]');
  COMMIT;
END;
/

PROMPT >> migrations/27_item_unit_link.sql complete.
