--==============================================================
-- deploy_ratecard.sql
-- Consolidated deployment: tables + views + ORDS module
-- for OC Volume Billing Rate Cards
--
-- Run as: CLEANSERITE schema
-- Via: SQL Developer Web at
--   http://129.153.17.160:8080/ords/cleanserite/_/sql
--==============================================================

-- ============================================================
-- STEP 1: Rate Card Tables
-- ============================================================

-- 1a. Header table
BEGIN
  EXECUTE IMMEDIATE '
  CREATE TABLE oc_rate_card (
    RATE_CARD_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    RATE_CARD_NUMBER   VARCHAR2(40 CHAR),
    CLIENT_ID          NUMBER             NOT NULL,
    CLIENT_NAME        VARCHAR2(200 CHAR) NOT NULL,
    OPPORTUNITY_NAME   VARCHAR2(125 CHAR) NOT NULL,
    OPPORTUNITY_ID     VARCHAR2(50 CHAR),
    CURRENCY_CODE      VARCHAR2(10 CHAR)  NOT NULL,
    CONTRACT_NUMBER    VARCHAR2(40 CHAR),
    STATUS             VARCHAR2(20)       DEFAULT ''Draft'' NOT NULL,
    VERSION_NO         NUMBER             DEFAULT 1 NOT NULL,
    CREATED_BY         VARCHAR2(100)      NOT NULL,
    CREATED_ON         TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
    UPDATED_BY         VARCHAR2(100),
    UPDATED_ON         TIMESTAMP,
    SUBMITTED_BY       VARCHAR2(100),
    SUBMITTED_ON       TIMESTAMP,
    L1_APPROVED_BY     VARCHAR2(100),
    L1_APPROVED_ON     TIMESTAMP,
    L2_APPROVED_BY     VARCHAR2(100),
    L2_APPROVED_ON     TIMESTAMP,
    CANCELLED_BY       VARCHAR2(100),
    CANCELLED_ON       TIMESTAMP,
    REJECTION_REASON   VARCHAR2(500 CHAR),
    CONSTRAINT chk_oc_rc_status CHECK (status IN
      (''Draft'',''PendingL1'',''PendingL2'',''Approved'',''Rejected'',''Cancelled'')),
    CONSTRAINT fk_oc_rc_client FOREIGN KEY (client_id)
      REFERENCES oc_customer(customer_id)
  )';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_client ON oc_rate_card(client_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_status ON oc_rate_card(status)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_opp ON oc_rate_card(opportunity_name)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- Sequence for Rate Card Number
BEGIN EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_rate_card_num START WITH 100001 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- Trigger: auto-populate RC-YYYY-NNNNNN
CREATE OR REPLACE TRIGGER trg_oc_rc_number
BEFORE INSERT ON oc_rate_card
FOR EACH ROW
BEGIN
  IF :NEW.rate_card_number IS NULL THEN
    :NEW.rate_card_number :=
      'RC-' || TO_CHAR(SYSDATE,'YYYY') || '-' || seq_oc_rate_card_num.NEXTVAL;
  END IF;
END;
/

-- 1b. Lines table
BEGIN
  EXECUTE IMMEDIATE '
  CREATE TABLE oc_rate_card_line (
    LINE_ID             NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    RATE_CARD_ID        NUMBER             NOT NULL,
    LINE_NO             NUMBER             NOT NULL,
    ITEM_ID             NUMBER             NOT NULL,
    ITEM_NAME           VARCHAR2(150 CHAR) NOT NULL,
    UNIT_ID             NUMBER             NOT NULL,
    UNIT_NAME           VARCHAR2(100 CHAR) NOT NULL,
    RATE_TYPE           VARCHAR2(30 CHAR)  NOT NULL,
    RATE                NUMBER(18,4),
    FIXED_AMOUNT        NUMBER(18,4),
    MBG_APPLICABLE      VARCHAR2(3)        DEFAULT ''No'' NOT NULL,
    MBG_AMOUNT          NUMBER(18,4),
    DEADBAND_APPLICABLE VARCHAR2(3)        DEFAULT ''No'' NOT NULL,
    DEADBAND_TYPE       VARCHAR2(30 CHAR),
    BASELINE_VOLUME     NUMBER(18,4),
    UPSIDE_PCT          NUMBER(5,2),
    DOWNSIDE_PCT        NUMBER(5,2),
    ARC_UNIT_RATE       NUMBER(18,4),
    RRC_UNIT_RATE       NUMBER(18,4),
    REVENUE_CALC_FROM   VARCHAR2(30 CHAR),
    QUARTERLY_ADHOC     VARCHAR2(3)        DEFAULT ''No'',
    CONSTRAINT fk_oc_rcl_hdr  FOREIGN KEY (rate_card_id)
      REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
    CONSTRAINT fk_oc_rcl_item FOREIGN KEY (item_id)
      REFERENCES oc_catalogue_item(item_id),
    CONSTRAINT fk_oc_rcl_unit FOREIGN KEY (unit_id)
      REFERENCES oc_catalogue_unit(unit_id),
    CONSTRAINT chk_oc_rcl_rate_type CHECK (rate_type IN
      (''Flat'',''Slab Incremental'',''Slab Bulk'',''Fixed Amount'')),
    CONSTRAINT chk_oc_rcl_mbg_flag  CHECK (mbg_applicable IN (''Yes'',''No'')),
    CONSTRAINT chk_oc_rcl_db_flag   CHECK (deadband_applicable IN (''Yes'',''No'')),
    CONSTRAINT chk_oc_rcl_db_type   CHECK (deadband_type IS NULL OR deadband_type IN
      (''Flat'',''Tier Based'',''Tier Range Based'')),
    CONSTRAINT chk_oc_rcl_mbg_amt   CHECK (mbg_applicable = ''No'' OR mbg_amount > 0),
    CONSTRAINT chk_oc_rcl_db_slab   CHECK (
       deadband_applicable = ''No''
       OR rate_type NOT IN (''Slab Incremental'',''Slab Bulk'')),
    CONSTRAINT chk_oc_rcl_db_fields CHECK (
       deadband_applicable = ''No''
       OR (deadband_type IS NOT NULL AND baseline_volume > 0
           AND upside_pct > 0 AND downside_pct > 0)),
    CONSTRAINT chk_oc_rcl_qa_flag   CHECK (quarterly_adhoc IS NULL OR quarterly_adhoc IN (''Yes'',''No'')),
    CONSTRAINT chk_oc_rcl_rev_from  CHECK (revenue_calc_from IS NULL OR revenue_calc_from IN
      (''Baseline Volume'',''Deadband Volume''))
  )';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_rcl_lineno ON oc_rate_card_line(rate_card_id, line_no)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rcl_item ON oc_rate_card_line(item_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rcl_unit ON oc_rate_card_line(unit_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- 1c. Slabs table
BEGIN
  EXECUTE IMMEDIATE '
  CREATE TABLE oc_rate_card_slab (
    SLAB_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    LINE_ID      NUMBER             NOT NULL,
    SLAB_NO      NUMBER             NOT NULL,
    VOLUME_FROM  NUMBER(18,4)       NOT NULL,
    VOLUME_TO    NUMBER(18,4),
    SLAB_RATE    NUMBER(18,4)       NOT NULL,
    CONSTRAINT fk_oc_slab_line FOREIGN KEY (line_id)
      REFERENCES oc_rate_card_line(line_id) ON DELETE CASCADE,
    CONSTRAINT chk_oc_slab_range
      CHECK (volume_to IS NULL OR volume_to > volume_from)
  )';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_slab_no ON oc_rate_card_slab(line_id, slab_no)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- 1d. Tiers table
BEGIN
  EXECUTE IMMEDIATE '
  CREATE TABLE oc_rate_card_tier (
    TIER_ID               NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    LINE_ID               NUMBER             NOT NULL,
    DIRECTION             VARCHAR2(3)        NOT NULL,
    TIER_NO               NUMBER             NOT NULL,
    TIER_LABEL            VARCHAR2(30 CHAR)  NOT NULL,
    UNIT_RATE_CHANGE_PCT  NUMBER(6,2)        NOT NULL,
    TIER_UNIT_RATE        NUMBER(18,4),
    TIER_AMOUNT           NUMBER(18,4),
    VOLUME_FROM           NUMBER(18,4),
    VOLUME_TO             NUMBER(18,4),
    CONSTRAINT fk_oc_tier_line FOREIGN KEY (line_id)
      REFERENCES oc_rate_card_line(line_id) ON DELETE CASCADE,
    CONSTRAINT chk_oc_tier_dir CHECK (direction IN (''ARC'',''RRC''))
  )';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE UNIQUE INDEX uk_oc_tier_no ON oc_rate_card_tier(line_id, direction, tier_no)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- 1e. Approval audit table
BEGIN
  EXECUTE IMMEDIATE '
  CREATE TABLE oc_rate_card_approval (
    APPROVAL_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    RATE_CARD_ID   NUMBER             NOT NULL,
    ACTION         VARCHAR2(20 CHAR)  NOT NULL,
    PREV_STATUS    VARCHAR2(20),
    NEW_STATUS     VARCHAR2(20),
    PERFORMED_BY   VARCHAR2(100)      NOT NULL,
    PERFORMED_ON   TIMESTAMP          DEFAULT SYSTIMESTAMP,
    COMMENTS       VARCHAR2(1000 CHAR),
    CONSTRAINT fk_oc_rca_hdr FOREIGN KEY (rate_card_id)
      REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
    CONSTRAINT chk_oc_rca_action CHECK (action IN
      (''Submit'',''ApproveL1'',''ApproveL2'',''Reject'',''Cancel'',''Copy''))
  )';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rca_hdr ON oc_rate_card_approval(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- 1f. History snapshot table
BEGIN
  EXECUTE IMMEDIATE '
  CREATE TABLE oc_rate_card_history (
    HISTORY_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    RATE_CARD_ID   NUMBER             NOT NULL,
    VERSION_NO     NUMBER             NOT NULL,
    SNAPSHOT_JSON  CLOB,
    CREATED_BY     VARCHAR2(100)      NOT NULL,
    CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
    CONSTRAINT fk_oc_rch_hdr FOREIGN KEY (rate_card_id)
      REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE
  )';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rch_hdr ON oc_rate_card_history(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/


-- ============================================================
-- STEP 2: Views
-- ============================================================

CREATE OR REPLACE VIEW v_oc_catalogue_item_lock AS
SELECT i.item_id,
       i.item_name,
       i.description,
       i.status,
       CASE WHEN EXISTS (
         SELECT 1
           FROM oc_rate_card_line rcl
           JOIN oc_rate_card      rc ON rc.rate_card_id = rcl.rate_card_id
          WHERE rcl.item_id = i.item_id
            AND rc.status <> 'Cancelled'
       ) THEN 'Y' ELSE 'N' END   AS is_locked,
       i.created_by, i.created_on, i.updated_by, i.updated_on
  FROM oc_catalogue_item i;
/

CREATE OR REPLACE VIEW v_oc_catalogue_unit_lock AS
SELECT u.unit_id,
       u.unit_name,
       u.description,
       u.status,
       CASE WHEN EXISTS (
         SELECT 1
           FROM oc_rate_card_line rcl
           JOIN oc_rate_card      rc ON rc.rate_card_id = rcl.rate_card_id
          WHERE rcl.unit_id = u.unit_id
            AND rc.status <> 'Cancelled'
       ) THEN 'Y' ELSE 'N' END   AS is_locked,
       u.created_by, u.created_on, u.updated_by, u.updated_on
  FROM oc_catalogue_unit u;
/

CREATE OR REPLACE VIEW v_oc_rate_card_summary AS
SELECT rc.rate_card_id,
       rc.rate_card_number,
       rc.client_name,
       rc.opportunity_name,
       rc.currency_code,
       rc.contract_number,
       rc.status,
       rc.created_by,
       rc.created_on,
       rc.updated_on,
       (SELECT COUNT(*) FROM oc_rate_card_line l
         WHERE l.rate_card_id = rc.rate_card_id) AS line_count
  FROM oc_rate_card rc;
/


-- ============================================================
-- STEP 3: ORDS Module oc.ratecard
-- ============================================================

-- Delete existing module if present (idempotent)
BEGIN
  ORDS.DELETE_MODULE(p_module_name => 'oc.ratecard');
  COMMIT;
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.ratecard',
    p_base_path      => '/oc/ratecards/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Volume Billing Rate Card (T1) -- nested JSON.');

  ----------------------------------------------------------------
  -- POST /oc/ratecards/  -- create header + lines + slabs + tiers
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>'');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => '',
    p_method       => 'POST',
    p_source_type  => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source       => q'[
DECLARE
  l_payload    CLOB := :body_text;
  l_rc_id      NUMBER;
  l_rc_num     VARCHAR2(40);
  l_status     VARCHAR2(20);
BEGIN
  INSERT INTO oc_rate_card (
    client_id, client_name, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by)
  VALUES (
    TO_NUMBER(JSON_VALUE(l_payload,'$.clientId')),
    JSON_VALUE(l_payload,'$.clientName'),
    JSON_VALUE(l_payload,'$.opportunityName'),
    JSON_VALUE(l_payload,'$.opportunityId'),
    JSON_VALUE(l_payload,'$.currencyCode'),
    JSON_VALUE(l_payload,'$.contractNumber'),
    NVL(JSON_VALUE(l_payload,'$.status'),'Draft'),
    NVL(TO_NUMBER(JSON_VALUE(l_payload,'$.versionNo')),1),
    JSON_VALUE(l_payload,'$.createdBy'))
  RETURNING rate_card_id, rate_card_number, status
       INTO l_rc_id, l_rc_num, l_status;

  -- lines
  FOR ln IN (
    SELECT line_no, item_id, item_name, unit_id, unit_name, rate_type,
           rate_val, fixed_amount, mbg_applicable, mbg_amount,
           deadband_applicable, deadband_type, baseline_volume,
           upside_pct, downside_pct, arc_unit_rate, rrc_unit_rate,
           revenue_calc_from, quarterly_adhoc, slabs_json, tiers_json
      FROM JSON_TABLE(l_payload, '$.lines[*]'
        COLUMNS (
          line_no              NUMBER          PATH '$.lineNo',
          item_id              NUMBER          PATH '$.itemId',
          item_name            VARCHAR2(150)   PATH '$.itemName',
          unit_id              NUMBER          PATH '$.unitId',
          unit_name            VARCHAR2(100)   PATH '$.unitName',
          rate_type            VARCHAR2(30)    PATH '$.rateType',
          rate_val             NUMBER          PATH '$.rate',
          fixed_amount         NUMBER          PATH '$.fixedAmount',
          mbg_applicable       VARCHAR2(3)     PATH '$.mbgApplicable',
          mbg_amount           NUMBER          PATH '$.mbgAmount',
          deadband_applicable  VARCHAR2(3)     PATH '$.deadbandApplicable',
          deadband_type        VARCHAR2(30)    PATH '$.deadbandType',
          baseline_volume      NUMBER          PATH '$.baselineVolume',
          upside_pct           NUMBER          PATH '$.upsidePct',
          downside_pct         NUMBER          PATH '$.downsidePct',
          arc_unit_rate        NUMBER          PATH '$.arcUnitRate',
          rrc_unit_rate        NUMBER          PATH '$.rrcUnitRate',
          revenue_calc_from    VARCHAR2(30)    PATH '$.revenueCalcFrom',
          quarterly_adhoc      VARCHAR2(3)     PATH '$.quarterlyAdhoc',
          slabs_json           CLOB   FORMAT JSON PATH '$.slabs',
          tiers_json           CLOB   FORMAT JSON PATH '$.tiers'))) LOOP

    DECLARE l_line_id NUMBER;
    BEGIN
      INSERT INTO oc_rate_card_line (
        rate_card_id, line_no, item_id, item_name, unit_id, unit_name,
        rate_type, rate, fixed_amount,
        mbg_applicable, mbg_amount,
        deadband_applicable, deadband_type,
        baseline_volume, upside_pct, downside_pct,
        arc_unit_rate, rrc_unit_rate,
        revenue_calc_from, quarterly_adhoc)
      VALUES (
        l_rc_id, ln.line_no, ln.item_id, ln.item_name, ln.unit_id, ln.unit_name,
        ln.rate_type, ln.rate_val, ln.fixed_amount,
        NVL(ln.mbg_applicable,'No'), ln.mbg_amount,
        NVL(ln.deadband_applicable,'No'), ln.deadband_type,
        ln.baseline_volume, ln.upside_pct, ln.downside_pct,
        ln.arc_unit_rate, ln.rrc_unit_rate,
        ln.revenue_calc_from, NVL(ln.quarterly_adhoc,'No'))
      RETURNING line_id INTO l_line_id;

      -- slabs
      IF ln.slabs_json IS NOT NULL THEN
        INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate)
        SELECT l_line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate
          FROM JSON_TABLE(ln.slabs_json, '$[*]'
               COLUMNS (slab_no     NUMBER PATH '$.slabNo',
                        volume_from NUMBER PATH '$.volumeFrom',
                        volume_to   NUMBER PATH '$.volumeTo',
                        slab_rate   NUMBER PATH '$.slabRate')) s;
      END IF;

      -- tiers
      IF ln.tiers_json IS NOT NULL THEN
        INSERT INTO oc_rate_card_tier (
          line_id, direction, tier_no, tier_label,
          unit_rate_change_pct, tier_unit_rate, tier_amount,
          volume_from, volume_to)
        SELECT l_line_id, t.direction, t.tier_no, t.tier_label,
               t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
               t.volume_from, t.volume_to
          FROM JSON_TABLE(ln.tiers_json, '$[*]'
               COLUMNS (direction           VARCHAR2(3)   PATH '$.direction',
                        tier_no             NUMBER        PATH '$.tierNo',
                        tier_label          VARCHAR2(30)  PATH '$.tierLabel',
                        unit_rate_change_pct NUMBER       PATH '$.unitRateChangePct',
                        tier_unit_rate      NUMBER        PATH '$.tierUnitRate',
                        tier_amount         NUMBER        PATH '$.tierAmount',
                        volume_from         NUMBER        PATH '$.volumeFrom',
                        volume_to           NUMBER        PATH '$.volumeTo')) t;
      END IF;
    END;
  END LOOP;

  :status_code := 201;
  HTP.P('{"rateCardId":' || l_rc_id ||
        ',"rateCardNumber":"' || l_rc_num ||
        '","status":"' || l_status || '"}');
  COMMIT;
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
    ]');

  ----------------------------------------------------------------
  -- GET /oc/ratecards/:id -- nested JSON
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => ':id',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_media,
    p_source       => q'[
SELECT 'application/json',
 JSON_OBJECT(
   'rateCardId'       VALUE rc.rate_card_id,
   'rateCardNumber'   VALUE rc.rate_card_number,
   'clientId'         VALUE rc.client_id,
   'clientName'       VALUE rc.client_name,
   'opportunityName'  VALUE rc.opportunity_name,
   'opportunityId'    VALUE rc.opportunity_id,
   'currencyCode'     VALUE rc.currency_code,
   'contractNumber'   VALUE rc.contract_number,
   'status'           VALUE rc.status,
   'versionNo'        VALUE rc.version_no,
   'createdBy'        VALUE rc.created_by,
   'createdOn'        VALUE rc.created_on,
   'lines'            VALUE (
     SELECT JSON_ARRAYAGG(
       JSON_OBJECT(
         'lineId'             VALUE ln.line_id,
         'lineNo'             VALUE ln.line_no,
         'itemId'             VALUE ln.item_id,
         'itemName'           VALUE ln.item_name,
         'unitId'             VALUE ln.unit_id,
         'unitName'           VALUE ln.unit_name,
         'rateType'           VALUE ln.rate_type,
         'rate'               VALUE ln.rate,
         'fixedAmount'        VALUE ln.fixed_amount,
         'mbgApplicable'      VALUE ln.mbg_applicable,
         'mbgAmount'          VALUE ln.mbg_amount,
         'deadbandApplicable' VALUE ln.deadband_applicable,
         'deadbandType'       VALUE ln.deadband_type,
         'baselineVolume'     VALUE ln.baseline_volume,
         'upsidePct'          VALUE ln.upside_pct,
         'downsidePct'        VALUE ln.downside_pct,
         'arcUnitRate'        VALUE ln.arc_unit_rate,
         'rrcUnitRate'        VALUE ln.rrc_unit_rate,
         'revenueCalcFrom'    VALUE ln.revenue_calc_from,
         'quarterlyAdhoc'     VALUE ln.quarterly_adhoc,
         'slabs' VALUE (
           SELECT JSON_ARRAYAGG(
             JSON_OBJECT(
               'slabNo' VALUE s.slab_no,
               'volumeFrom' VALUE s.volume_from,
               'volumeTo'   VALUE s.volume_to,
               'slabRate'   VALUE s.slab_rate)
             ORDER BY s.slab_no RETURNING CLOB)
             FROM oc_rate_card_slab s
            WHERE s.line_id = ln.line_id),
         'tiers' VALUE (
           SELECT JSON_ARRAYAGG(
             JSON_OBJECT(
               'direction'          VALUE t.direction,
               'tierNo'             VALUE t.tier_no,
               'tierLabel'          VALUE t.tier_label,
               'unitRateChangePct'  VALUE t.unit_rate_change_pct,
               'tierUnitRate'       VALUE t.tier_unit_rate,
               'tierAmount'         VALUE t.tier_amount,
               'volumeFrom'        VALUE t.volume_from,
               'volumeTo'          VALUE t.volume_to)
             ORDER BY t.direction, t.tier_no RETURNING CLOB)
             FROM oc_rate_card_tier t
            WHERE t.line_id = ln.line_id)
         RETURNING CLOB)
         ORDER BY ln.line_no RETURNING CLOB)
       FROM oc_rate_card_line ln
      WHERE ln.rate_card_id = rc.rate_card_id)
   RETURNING CLOB)
  FROM oc_rate_card rc
 WHERE rc.rate_card_id = :id
    ]');

  ----------------------------------------------------------------
  -- GET /oc/ratecards/list -- list all (uses summary view)
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>'list');
  ORDS.DEFINE_HANDLER(
    p_module_name  => 'oc.ratecard',
    p_pattern      => 'list',
    p_method       => 'GET',
    p_source_type  => ORDS.source_type_collection_feed,
    p_source       => q'[
      SELECT rate_card_id, rate_card_number, client_name,
             opportunity_name, currency_code, contract_number,
             status, created_by, created_on, line_count
        FROM v_oc_rate_card_summary
       WHERE (:status IS NULL OR status = :status)
         AND (:client_name IS NULL OR UPPER(client_name) LIKE '%' || UPPER(:client_name) || '%')
       ORDER BY created_on DESC
    ]');

  COMMIT;
END;
/


-- ============================================================
-- STEP 4: State transition handlers (submit, approve, reject, cancel)
-- ============================================================

BEGIN
  FOR a IN (
    SELECT 'submit'      pattern, 'Submit'      action, 'Draft,PendingL1' from_st, 'PendingL1' to_st FROM dual UNION ALL
    SELECT 'approve-l1', 'ApproveL1', 'PendingL1', 'PendingL2' FROM dual UNION ALL
    SELECT 'approve-l2', 'ApproveL2', 'PendingL2', 'Approved'  FROM dual UNION ALL
    SELECT 'reject',     'Reject',    'PendingL1,PendingL2', 'Rejected'  FROM dual UNION ALL
    SELECT 'cancel',     'Cancel',    'Draft,PendingL1,PendingL2,Approved,Rejected', 'Cancelled' FROM dual
  ) LOOP
    ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard',
      p_pattern => ':id/' || a.pattern);
    ORDS.DEFINE_HANDLER(
      p_module_name => 'oc.ratecard',
      p_pattern     => ':id/' || a.pattern,
      p_method      => 'POST',
      p_source_type => ORDS.source_type_plsql,
      p_mimes_allowed=> 'application/json',
      p_source      => q'[
DECLARE
  l_body     CLOB := :body_text;
  l_user     VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_comments VARCHAR2(1000):= JSON_VALUE(l_body,'$.comments');
  l_prev     VARCHAR2(20);
  l_allowed  VARCHAR2(200) := ']' || a.from_st || q'[';
  l_to       VARCHAR2(20)  := ']' || a.to_st   || q'[';
  l_action   VARCHAR2(30)  := ']' || a.action  || q'[';
BEGIN
  SELECT status INTO l_prev FROM oc_rate_card
    WHERE rate_card_id = :id FOR UPDATE;

  IF INSTR(','||l_allowed||',' , ','||l_prev||',') = 0 THEN
    :status_code := 409;
    HTP.P('{"error":"invalid transition from ' || l_prev ||
          ' via ' || l_action || '"}');
    RETURN;
  END IF;

  -- SOD enforcement
  IF l_action = 'ApproveL1' THEN
    DECLARE l_sub VARCHAR2(100);
    BEGIN
      SELECT submitted_by INTO l_sub FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_sub IS NOT NULL AND UPPER(l_sub) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L1 approver cannot equal submitter"}');
        RETURN;
      END IF;
    END;
  ELSIF l_action = 'ApproveL2' THEN
    DECLARE l_l1 VARCHAR2(100);
    BEGIN
      SELECT l1_approved_by INTO l_l1 FROM oc_rate_card WHERE rate_card_id = :id;
      IF l_l1 IS NOT NULL AND UPPER(l_l1) = UPPER(l_user) THEN
        :status_code := 403;
        HTP.P('{"error":"SOD: L2 approver cannot equal L1 approver"}');
        RETURN;
      END IF;
    END;
  END IF;

  UPDATE oc_rate_card
     SET status           = l_to,
         updated_by       = l_user,
         updated_on       = SYSTIMESTAMP,
         submitted_by     = CASE WHEN l_action='Submit'     THEN l_user ELSE submitted_by     END,
         submitted_on     = CASE WHEN l_action='Submit'     THEN SYSTIMESTAMP ELSE submitted_on END,
         l1_approved_by   = CASE WHEN l_action='ApproveL1'  THEN l_user ELSE l1_approved_by   END,
         l1_approved_on   = CASE WHEN l_action='ApproveL1'  THEN SYSTIMESTAMP ELSE l1_approved_on END,
         l2_approved_by   = CASE WHEN l_action='ApproveL2'  THEN l_user ELSE l2_approved_by   END,
         l2_approved_on   = CASE WHEN l_action='ApproveL2'  THEN SYSTIMESTAMP ELSE l2_approved_on END,
         cancelled_by     = CASE WHEN l_action='Cancel'     THEN l_user ELSE cancelled_by     END,
         cancelled_on     = CASE WHEN l_action='Cancel'     THEN SYSTIMESTAMP ELSE cancelled_on END,
         rejection_reason = CASE WHEN l_action='Reject'     THEN l_comments ELSE rejection_reason END
   WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card_approval (
    rate_card_id, action, prev_status, new_status, performed_by, comments)
  VALUES (:id, l_action, l_prev, l_to, l_user, l_comments);

  COMMIT;
  HTP.P('{"rateCardId":' || :id || ',"prevStatus":"' || l_prev ||
        '","status":"' || l_to || '"}');
EXCEPTION WHEN OTHERS THEN
  ROLLBACK;
  :status_code := 400;
  HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
END;
      ]');
  END LOOP;

  ----------------------------------------------------------------
  -- POST /oc/ratecards/:id/copy -- clone to new Draft
  ----------------------------------------------------------------
  ORDS.DEFINE_TEMPLATE(p_module_name=>'oc.ratecard', p_pattern=>':id/copy');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.ratecard',
    p_pattern     => ':id/copy',
    p_method      => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_mimes_allowed=> 'application/json',
    p_source      => q'[
DECLARE
  l_body  CLOB := :body_text;
  l_user  VARCHAR2(100) := JSON_VALUE(l_body,'$.actor');
  l_new   NUMBER;
  l_src   oc_rate_card%ROWTYPE;
BEGIN
  SELECT * INTO l_src FROM oc_rate_card WHERE rate_card_id = :id;

  INSERT INTO oc_rate_card (
    client_id, client_name, opportunity_name, opportunity_id,
    currency_code, contract_number, status, version_no, created_by)
  VALUES (
    l_src.client_id, l_src.client_name, l_src.opportunity_name, l_src.opportunity_id,
    l_src.currency_code, l_src.contract_number, 'Draft', NVL(l_src.version_no,1) + 1, l_user)
  RETURNING rate_card_id INTO l_new;

  INSERT INTO oc_rate_card_line (
    rate_card_id, line_no, item_id, item_name, unit_id, unit_name,
    rate_type, rate, fixed_amount,
    mbg_applicable, mbg_amount,
    deadband_applicable, deadband_type,
    baseline_volume, upside_pct, downside_pct,
    arc_unit_rate, rrc_unit_rate,
    revenue_calc_from, quarterly_adhoc)
  SELECT l_new, line_no, item_id, item_name, unit_id, unit_name,
         rate_type, rate, fixed_amount,
         mbg_applicable, mbg_amount,
         deadband_applicable, deadband_type,
         baseline_volume, upside_pct, downside_pct,
         arc_unit_rate, rrc_unit_rate,
         revenue_calc_from, quarterly_adhoc
    FROM oc_rate_card_line WHERE rate_card_id = :id;

  -- copy slabs
  INSERT INTO oc_rate_card_slab (line_id, slab_no, volume_from, volume_to, slab_rate)
  SELECT nl.line_id, s.slab_no, s.volume_from, s.volume_to, s.slab_rate
    FROM oc_rate_card_line ol
    JOIN oc_rate_card_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
    JOIN oc_rate_card_slab  s  ON s.line_id = ol.line_id
   WHERE ol.rate_card_id = :id;

  -- copy tiers
  INSERT INTO oc_rate_card_tier (
    line_id, direction, tier_no, tier_label,
    unit_rate_change_pct, tier_unit_rate, tier_amount,
    volume_from, volume_to)
  SELECT nl.line_id, t.direction, t.tier_no, t.tier_label,
         t.unit_rate_change_pct, t.tier_unit_rate, t.tier_amount,
         t.volume_from, t.volume_to
    FROM oc_rate_card_line ol
    JOIN oc_rate_card_line nl ON nl.rate_card_id = l_new AND nl.line_no = ol.line_no
    JOIN oc_rate_card_tier  t  ON t.line_id = ol.line_id
   WHERE ol.rate_card_id = :id;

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
    ]');

  COMMIT;
END;
/


-- ============================================================
-- STEP 5: Verify
-- ============================================================

SELECT name, uri_prefix, status
  FROM user_ords_modules
 WHERE name = 'oc.ratecard';

SELECT t.uri_template, h.method
  FROM user_ords_modules  m
  JOIN user_ords_templates t ON t.module_id = m.id
  JOIN user_ords_handlers  h ON h.template_id = t.id
 WHERE m.name = 'oc.ratecard'
 ORDER BY t.uri_template, h.method;
