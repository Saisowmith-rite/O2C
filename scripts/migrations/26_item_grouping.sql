--==============================================================
-- migrations/26_item_grouping.sql
-- O2C Platform — Item Grouping master (new catalogue master)
--
-- Adds:
--   * OC_ITEM_GROUPING table (master, e.g. AMS, IMS, BPOS, Manufacturing)
--   * OC_CATALOGUE_ITEM.ITEM_GROUPING_ID column + FK (items reference a grouping)
--   * AutoREST enable on OC_ITEM_GROUPING (alias oc_item_groupings)
--   * oc.masters handlers: item-groupings POST/PUT/DELETE + in-use-item-groupings GET
--   * oc.lov handler:     active-item-groupings GET
--   * Seed groupings: AMS, IMS, BPOS, Manufacturing
--
-- Idempotent: -955 (exists) / -1430 (column exists) / -2275 (fk exists) guards
--             and MERGE for seed. Safe to re-run.
-- Depends on: core/01_master_tables.sql, core/ords/01-03
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/6] OC_ITEM_GROUPING table
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_item_grouping (
      GROUPING_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      GROUPING_NAME   VARCHAR2(150 CHAR) NOT NULL,
      DESCRIPTION     VARCHAR2(500 CHAR),
      EFFECTIVE_DATE  DATE,
      STATUS          VARCHAR2(20)       DEFAULT 'Active' NOT NULL,
      CREATED_BY      VARCHAR2(100)      NOT NULL,
      CREATED_ON      TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY      VARCHAR2(100),
      UPDATED_ON      TIMESTAMP,
      CONSTRAINT chk_oc_ig_status CHECK (status IN ('Active','Inactive')),
      CONSTRAINT uk_oc_ig_name    UNIQUE (grouping_name)
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/6] OC_CATALOGUE_ITEM.ITEM_GROUPING_ID column + FK
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_catalogue_item ADD (item_grouping_id NUMBER)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN NULL; ELSE RAISE; END IF;  -- column already exists
END;
/

BEGIN
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_item_grouping ON oc_catalogue_item(item_grouping_id)';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_catalogue_item ADD CONSTRAINT fk_oc_item_grouping
      FOREIGN KEY (item_grouping_id) REFERENCES oc_item_grouping(grouping_id)
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 THEN NULL; ELSE RAISE; END IF;  -- fk already exists
END;
/


PROMPT ============================================================
PROMPT [3/6] AutoREST enable OC_ITEM_GROUPING
PROMPT ============================================================

BEGIN
  ORDS.ENABLE_OBJECT(
    p_enabled        => TRUE,
    p_schema         => SYS_CONTEXT('USERENV','CURRENT_USER'),
    p_object         => 'OC_ITEM_GROUPING',
    p_object_type    => 'TABLE',
    p_object_alias   => 'oc_item_groupings',
    p_auto_rest_auth => FALSE
  );
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('AutoREST enable note: ' || SQLERRM);
END;
/


PROMPT ============================================================
PROMPT [4/6] oc.masters handlers — item-groupings
PROMPT ============================================================

PROMPT -- POST /oc/masters/item-groupings
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'item-groupings');
  ORDS.DEFINE_HANDLER(
    p_module_name=>'oc.masters', p_pattern=>'item-groupings', p_method=>'POST',
    p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
    p_source=>q'[
  DECLARE
    l_body CLOB := :body_text; l_id NUMBER;
  BEGIN
    INSERT INTO oc_item_grouping (grouping_name, description, effective_date, status, created_by)
    VALUES (JSON_VALUE(l_body,'$.groupingName'), JSON_VALUE(l_body,'$.description'),
            TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD'),
            NVL(JSON_VALUE(l_body,'$.status'),'Active'), JSON_VALUE(l_body,'$.createdBy'))
    RETURNING grouping_id INTO l_id;
    COMMIT; :status_code := 201;
    HTP.P('{"groupingId":' || l_id || '}');
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
  COMMIT;
END;
/

PROMPT -- PUT + DELETE /oc/masters/item-groupings/:grouping_id
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'item-groupings/:grouping_id');
  ORDS.DEFINE_HANDLER(
    p_module_name=>'oc.masters', p_pattern=>'item-groupings/:grouping_id', p_method=>'PUT',
    p_source_type=>ORDS.source_type_plsql, p_mimes_allowed=>'application/json',
    p_source=>q'[
  DECLARE
    l_body       CLOB         := :body_text;
    l_status     VARCHAR2(20) := JSON_VALUE(l_body,'$.status');
    l_grp_name   VARCHAR2(150):= JSON_VALUE(l_body,'$.groupingName');
    l_desc       VARCHAR2(500):= JSON_VALUE(l_body,'$.description');
    l_eff_date   DATE         := TO_DATE(JSON_VALUE(l_body,'$.effectiveDate'),'YYYY-MM-DD');
    l_updated_by VARCHAR2(100):= NVL(JSON_VALUE(l_body,'$.updatedBy'),'VBCS_USER');
  BEGIN
    UPDATE oc_item_grouping
      SET status = NVL(l_status, status), grouping_name = NVL(l_grp_name, grouping_name),
          description = NVL(l_desc, description), effective_date = l_eff_date,
          updated_by = l_updated_by, updated_on = SYSTIMESTAMP
    WHERE grouping_id = :grouping_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Not found"}');
    ELSE COMMIT; HTP.P('{"groupingId":' || :grouping_id || '}'); END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');

  ORDS.DEFINE_HANDLER(
    p_module_name=>'oc.masters', p_pattern=>'item-groupings/:grouping_id', p_method=>'DELETE',
    p_source_type=>ORDS.source_type_plsql,
    p_source=>q'[
  DECLARE
    l_grp_name  VARCHAR2(150);
    l_item_cnt  NUMBER := 0;
  BEGIN
    BEGIN
      SELECT grouping_name INTO l_grp_name FROM oc_item_grouping WHERE grouping_id = :grouping_id;
    EXCEPTION WHEN NO_DATA_FOUND THEN
      :status_code := 404; HTP.P('{"error":"Item grouping not found"}'); RETURN;
    END;

    SELECT COUNT(*) INTO l_item_cnt
      FROM oc_catalogue_item WHERE item_grouping_id = :grouping_id;

    IF l_item_cnt > 0 THEN
      :status_code := 409;
      HTP.P('{"error":"Cannot delete grouping ' || REPLACE(l_grp_name,'''','\''') ||
            ' — it is referenced by ' || l_item_cnt || ' item(s)."}');
      RETURN;
    END IF;

    DELETE FROM oc_item_grouping WHERE grouping_id = :grouping_id;
    IF SQL%ROWCOUNT = 0 THEN :status_code := 404; HTP.P('{"error":"Item grouping not found"}');
    ELSE COMMIT; :status_code := 204; END IF;
  EXCEPTION WHEN OTHERS THEN ROLLBACK; :status_code := 400;
    HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
  END;]');
  COMMIT;
END;
/

PROMPT -- GET /oc/masters/in-use-item-groupings
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.masters', p_pattern=>'in-use-item-groupings');
  ORDS.DEFINE_HANDLER(
    p_module_name=>'oc.masters', p_pattern=>'in-use-item-groupings',
    p_method=>'GET', p_source_type=>ORDS.source_type_collection_feed,
    p_source=>q'[SELECT DISTINCT item_grouping_id AS "id" FROM oc_catalogue_item WHERE item_grouping_id IS NOT NULL]');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [5/6] oc.lov handler — active-item-groupings
PROMPT ============================================================

BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.lov', p_pattern=>'active-item-groupings');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.lov', p_pattern => 'active-item-groupings',
    p_method => 'GET', p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT grouping_id, grouping_name, description
        FROM oc_item_grouping
       WHERE status = 'Active'
       ORDER BY UPPER(grouping_name)
    ]');
  COMMIT;
END;
/


PROMPT ============================================================
PROMPT [6/6] Seed item groupings
PROMPT ============================================================

MERGE INTO oc_item_grouping ig
USING (SELECT 'AMS'           grouping_name, 'Application Management Services' descr FROM dual UNION ALL
       SELECT 'IMS',          'Infrastructure Management Services'                  FROM dual UNION ALL
       SELECT 'BPOS',         'Business Process Outsourcing Services'               FROM dual UNION ALL
       SELECT 'Manufacturing','Manufacturing'                                       FROM dual) s
ON (UPPER(ig.grouping_name) = UPPER(s.grouping_name))
WHEN NOT MATCHED THEN
  INSERT (grouping_name, description, status, created_by)
  VALUES (s.grouping_name, s.descr, 'Active', 'SEED');

COMMIT;

PROMPT >> migrations/26_item_grouping.sql complete.
