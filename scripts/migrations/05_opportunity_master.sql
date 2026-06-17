--==============================================================
-- migrations/05_opportunity_master.sql
-- O2C Platform — Opportunity Master
--
-- 1. Creates OC_OPPORTUNITIES_MASTER
-- 2. Alters OC_RATE_CARD  — renames OPPORTUNITY_ID VARCHAR2 to legacy,
--                            adds OPPORTUNITY_ID NUMBER FK
-- 3. Alters OC_ESTIMATION — same pattern
-- 4. Registers ORDS handlers in oc.masters module
--
-- Idempotent. Run as the ORDS-enabled schema in SQL Developer.
-- Depends on: core/01_master_tables (oc_customer)
--             core/02_rate_card_header (oc_rate_card)
--             models/estimation/02_estimation_header (oc_estimation)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

-- ============================================================
-- [1/6] OC_OPPORTUNITIES_MASTER — master table
-- ============================================================
PROMPT
PROMPT [1/6] OC_OPPORTUNITIES_MASTER — create table
PROMPT

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_opportunities_master (
      OPPORTUNITY_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      OPPORTUNITY_NAME  VARCHAR2(200 CHAR) NOT NULL,
      CLIENT_ID         NUMBER             NOT NULL,
      STATUS            VARCHAR2(20)       DEFAULT 'Open' NOT NULL,
      CREATED_BY        VARCHAR2(100),
      CREATED_ON        TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY        VARCHAR2(100),
      UPDATED_ON        TIMESTAMP,
      CONSTRAINT uq_opp_name   UNIQUE (opportunity_name),
      CONSTRAINT chk_opp_status CHECK (status IN ('Open','Won','Lost')),
      CONSTRAINT fk_opp_client  FOREIGN KEY (client_id)
        REFERENCES oc_customer(customer_id)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('OC_OPPORTUNITIES_MASTER created.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('OC_OPPORTUNITIES_MASTER already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_opp_client ON oc_opportunities_master(client_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_opp_status ON oc_opportunities_master(status)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- ============================================================
-- [2/6] OC_RATE_CARD — rename legacy OPPORTUNITY_ID, add NUMBER FK
-- ============================================================
PROMPT
PROMPT [2/6] OC_RATE_CARD — rename opportunity_id VARCHAR2 to legacy column
PROMPT

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card RENAME COLUMN opportunity_id TO opportunity_id_legacy';
  DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD.OPPORTUNITY_ID renamed to OPPORTUNITY_ID_LEGACY.');
EXCEPTION WHEN OTHERS THEN
  -- ORA-00904: column already renamed; ORA-01430: column doesn't exist
  DBMS_OUTPUT.PUT_LINE('OPPORTUNITY_ID rename skipped (may already be renamed): ' || SQLERRM);
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rate_card ADD opportunity_id NUMBER';
  DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD.OPPORTUNITY_ID (NUMBER) column added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('OC_RATE_CARD.OPPORTUNITY_ID (NUMBER) already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_rate_card ADD CONSTRAINT fk_oc_rc_opp
      FOREIGN KEY (opportunity_id) REFERENCES oc_opportunities_master(opportunity_id)
  ]';
  DBMS_OUTPUT.PUT_LINE('FK fk_oc_rc_opp added on OC_RATE_CARD.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 OR SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('FK fk_oc_rc_opp already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_opp_id ON oc_rate_card(opportunity_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- ============================================================
-- [3/6] OC_ESTIMATION — rename legacy OPPORTUNITY_ID, add NUMBER FK
-- ============================================================
PROMPT
PROMPT [3/6] OC_ESTIMATION — rename opportunity_id VARCHAR2 to legacy column
PROMPT

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_estimation RENAME COLUMN opportunity_id TO opportunity_id_legacy';
  DBMS_OUTPUT.PUT_LINE('OC_ESTIMATION.OPPORTUNITY_ID renamed to OPPORTUNITY_ID_LEGACY.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('OPPORTUNITY_ID rename skipped (may already be renamed): ' || SQLERRM);
END;
/

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_estimation ADD opportunity_id NUMBER';
  DBMS_OUTPUT.PUT_LINE('OC_ESTIMATION.OPPORTUNITY_ID (NUMBER) column added.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN
    DBMS_OUTPUT.PUT_LINE('OC_ESTIMATION.OPPORTUNITY_ID (NUMBER) already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_estimation ADD CONSTRAINT fk_oc_est_opp
      FOREIGN KEY (opportunity_id) REFERENCES oc_opportunities_master(opportunity_id)
  ]';
  DBMS_OUTPUT.PUT_LINE('FK fk_oc_est_opp added on OC_ESTIMATION.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -2275 OR SQLCODE = -2264 THEN
    DBMS_OUTPUT.PUT_LINE('FK fk_oc_est_opp already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_opp_id ON oc_estimation(opportunity_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- ============================================================
-- [4/6] ORDS — ensure oc.masters module exists
-- ============================================================
PROMPT
PROMPT [4/6] ORDS — oc.masters module
PROMPT

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.masters',
    p_base_path      => '/oc/masters/',
    p_items_per_page => 25,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC master data CRUD module'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('oc.masters module defined/updated.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('oc.masters module error: ' || SQLERRM);
END;
/

-- ============================================================
-- [5/6] ORDS — opportunity handlers (list, create, update, delete)
-- ============================================================
PROMPT
PROMPT [5/6] ORDS — opportunity handlers
PROMPT

-- LIST (GET with client_name join)
BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
      SELECT
        o.opportunity_id,
        o.opportunity_name,
        o.client_id,
        c.customer_name  AS client_name,
        o.status,
        o.created_by,
        o.created_on,
        o.updated_by,
        o.updated_on
      FROM oc_opportunities_master o
      JOIN oc_customer c ON c.customer_id = o.client_id
      ORDER BY o.opportunity_name
    ]',
    p_comments       => 'List all opportunities with client name'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET opportunities handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('GET opportunities handler error: ' || SQLERRM);
END;
/

-- CREATE (POST)
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities',
    p_method         => 'POST',
    p_source_type    => ORDS.source_type_plsql,
    p_source         => q'[
      DECLARE
        v_id   NUMBER;
        v_name VARCHAR2(200) := :opportunityName;
        v_cid  NUMBER        := :clientId;
        v_st   VARCHAR2(20)  := NVL(:status, 'Open');
        v_by   VARCHAR2(100) := NVL(:createdBy, 'SYSTEM');
      BEGIN
        IF v_name IS NULL THEN
          :status_code := 400;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','opportunityName is required');
          APEX_JSON.CLOSE_OBJECT;
          RETURN;
        END IF;
        IF v_cid IS NULL THEN
          :status_code := 400;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','clientId is required');
          APEX_JSON.CLOSE_OBJECT;
          RETURN;
        END IF;
        INSERT INTO oc_opportunities_master
          (opportunity_name, client_id, status, created_by, created_on)
        VALUES
          (v_name, v_cid, v_st, v_by, SYSTIMESTAMP)
        RETURNING opportunity_id INTO v_id;
        COMMIT;
        :status_code := 201;
        APEX_JSON.OPEN_OBJECT;
        APEX_JSON.WRITE('opportunityId', v_id);
        APEX_JSON.CLOSE_OBJECT;
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK;
          :status_code := 400;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','Opportunity name already exists');
          APEX_JSON.CLOSE_OBJECT;
        WHEN OTHERS THEN
          ROLLBACK;
          :status_code := 500;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error', SQLERRM);
          APEX_JSON.CLOSE_OBJECT;
      END;
    ]',
    p_comments => 'Create an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('POST opportunities handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('POST opportunities handler error: ' || SQLERRM);
END;
/

-- UPDATE (PUT /:opportunity_id)
BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.masters',
    p_pattern     => 'opportunities/:opportunity_id'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities/:opportunity_id',
    p_method         => 'PUT',
    p_source_type    => ORDS.source_type_plsql,
    p_source         => q'[
      DECLARE
        v_id   NUMBER        := :opportunity_id;
        v_name VARCHAR2(200) := :opportunityName;
        v_cid  NUMBER        := :clientId;
        v_st   VARCHAR2(20)  := :status;
        v_by   VARCHAR2(100) := NVL(:updatedBy, 'SYSTEM');
        v_rows NUMBER;
      BEGIN
        UPDATE oc_opportunities_master
        SET
          opportunity_name = NVL(v_name, opportunity_name),
          client_id        = NVL(v_cid,  client_id),
          status           = NVL(v_st,   status),
          updated_by       = v_by,
          updated_on       = SYSTIMESTAMP
        WHERE opportunity_id = v_id;
        v_rows := SQL%ROWCOUNT;
        IF v_rows = 0 THEN
          ROLLBACK;
          :status_code := 404;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','Opportunity not found');
          APEX_JSON.CLOSE_OBJECT;
          RETURN;
        END IF;
        COMMIT;
        :status_code := 200;
        APEX_JSON.OPEN_OBJECT;
        APEX_JSON.WRITE('opportunityId', v_id);
        APEX_JSON.CLOSE_OBJECT;
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK;
          :status_code := 400;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','Opportunity name already exists');
          APEX_JSON.CLOSE_OBJECT;
        WHEN OTHERS THEN
          ROLLBACK;
          :status_code := 500;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error', SQLERRM);
          APEX_JSON.CLOSE_OBJECT;
      END;
    ]',
    p_comments => 'Update an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('PUT opportunities/:id handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('PUT opportunities/:id handler error: ' || SQLERRM);
END;
/

-- DELETE
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.masters',
    p_pattern        => 'opportunities/:opportunity_id',
    p_method         => 'DELETE',
    p_source_type    => ORDS.source_type_plsql,
    p_source         => q'[
      DECLARE
        v_id   NUMBER := :opportunity_id;
        v_rows NUMBER;
      BEGIN
        DELETE FROM oc_opportunities_master WHERE opportunity_id = v_id;
        v_rows := SQL%ROWCOUNT;
        IF v_rows = 0 THEN
          ROLLBACK;
          :status_code := 404;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error','Opportunity not found');
          APEX_JSON.CLOSE_OBJECT;
          RETURN;
        END IF;
        COMMIT;
        :status_code := 200;
        APEX_JSON.OPEN_OBJECT;
        APEX_JSON.WRITE('opportunityId', v_id);
        APEX_JSON.CLOSE_OBJECT;
      EXCEPTION
        WHEN OTHERS THEN
          ROLLBACK;
          :status_code := 409;
          APEX_JSON.OPEN_OBJECT;
          APEX_JSON.WRITE('error', 'Cannot delete: opportunity is referenced by rate cards or estimations');
          APEX_JSON.CLOSE_OBJECT;
      END;
    ]',
    p_comments => 'Delete an opportunity'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('DELETE opportunities/:id handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('DELETE opportunities/:id handler error: ' || SQLERRM);
END;
/

-- ============================================================
-- [6/6] ORDS — LOV endpoint: opportunities with client_name
-- ============================================================
PROMPT
PROMPT [6/6] ORDS — oc.lov opportunities LOV
PROMPT

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.lov',
    p_base_path      => '/oc/lov/',
    p_items_per_page => 100,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC LOV endpoints'
  );
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('oc.lov module already exists or error: ' || SQLERRM);
END;
/

BEGIN
  ORDS.DEFINE_TEMPLATE(
    p_module_name => 'oc.lov',
    p_pattern     => 'opportunities'
  );
  ORDS.DEFINE_HANDLER(
    p_module_name    => 'oc.lov',
    p_pattern        => 'opportunities',
    p_method         => 'GET',
    p_source_type    => ORDS.source_type_collection_feed,
    p_source         => q'[
      SELECT
        o.opportunity_id,
        o.opportunity_name,
        o.client_id,
        c.customer_name  AS client_name,
        o.status
      FROM oc_opportunities_master o
      JOIN oc_customer c ON c.customer_id = o.client_id
      WHERE (:p_status IS NULL OR o.status = :p_status)
      ORDER BY o.opportunity_name
    ]',
    p_comments => 'LOV: opportunities with client name for dropdowns'
  );
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET oc.lov/opportunities handler defined.');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('LOV opportunities handler error: ' || SQLERRM);
END;
/

PROMPT
PROMPT ============================================================
PROMPT Migration 05_opportunity_master complete.
PROMPT ============================================================
