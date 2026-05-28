--==============================================================
-- 02_oc_ratecard_tables.sql
-- OC Volume Billing -- Rate Card (T1) schema
-- All tables use OC_ prefix. Fully self-contained.
-- Depends on: 01_oc_master_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/6] OC_RATE_CARD -- header
PROMPT ============================================================

CREATE TABLE oc_rate_card (
  RATE_CARD_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  RATE_CARD_NUMBER   VARCHAR2(40 CHAR),                    -- auto RC-YYYY-NNNNNN
  CLIENT_ID          NUMBER             NOT NULL,          -- FK -> OC_CUSTOMER
  CLIENT_NAME        VARCHAR2(200 CHAR) NOT NULL,          -- denormalised for reporting
  OPPORTUNITY_NAME   VARCHAR2(125 CHAR) NOT NULL,
  OPPORTUNITY_ID     VARCHAR2(50 CHAR),
  CURRENCY_CODE      VARCHAR2(10 CHAR)  NOT NULL,
  CONTRACT_NUMBER    VARCHAR2(40 CHAR),
  STATUS             VARCHAR2(20)       DEFAULT 'Draft' NOT NULL,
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
    ('Draft','PendingL1','PendingL2','Approved','Rejected','Cancelled')),
  CONSTRAINT fk_oc_rc_client FOREIGN KEY (client_id)
    REFERENCES oc_customer(customer_id)
);

CREATE INDEX ix_oc_rc_client  ON oc_rate_card(client_id);
CREATE INDEX ix_oc_rc_status  ON oc_rate_card(status);
CREATE INDEX ix_oc_rc_opp     ON oc_rate_card(opportunity_name);

-- Sequence for human-readable Rate Card Number
CREATE SEQUENCE seq_oc_rate_card_num START WITH 100001 INCREMENT BY 1 NOCACHE;

-- Auto-populate: RC-YYYY-NNNNNN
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


PROMPT ============================================================
PROMPT [2/6] OC_RATE_CARD_LINE -- per Item/Unit line
PROMPT ============================================================

CREATE TABLE oc_rate_card_line (
  LINE_ID             NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  RATE_CARD_ID        NUMBER             NOT NULL,
  LINE_NO             NUMBER             NOT NULL,
  ITEM_ID             NUMBER             NOT NULL,         -- FK -> OC_CATALOGUE_ITEM
  -- ITEM_NAME removed: resolved via FK to OC_CATALOGUE_ITEM.ITEM_NAME
  UNIT_ID             NUMBER             NOT NULL,         -- FK -> OC_CATALOGUE_UNIT
  -- UNIT_NAME removed: resolved via FK to OC_CATALOGUE_UNIT.UNIT_NAME
  RATE_TYPE           VARCHAR2(30 CHAR)  NOT NULL,
  RATE                NUMBER(18,4),                        -- Flat rate value; also used as base rate for Fixed Amount + Flat deadband
  FIXED_AMOUNT        NUMBER(18,4),                        -- Fixed Amount value
  -- MBG
  MBG_APPLICABLE      VARCHAR2(3)        DEFAULT 'No' NOT NULL,
  MBG_AMOUNT          NUMBER(18,4),
  -- Deadband
  DEADBAND_APPLICABLE VARCHAR2(3)        DEFAULT 'No' NOT NULL,
  DEADBAND_TYPE       VARCHAR2(30 CHAR),                   -- Flat / Tier Based / Tier Range Based
  BASELINE_VOLUME     NUMBER(18,4),
  UPSIDE_PCT          NUMBER(5,2),                         -- e.g. 10 = 10%
  DOWNSIDE_PCT        NUMBER(5,2),
  ARC_UNIT_RATE       NUMBER(18,4),                        -- Flat deadband only
  RRC_UNIT_RATE       NUMBER(18,4),                        -- Flat deadband only
  REVENUE_CALC_FROM   VARCHAR2(30 CHAR),                   -- 'Baseline Volume' / 'Deadband Volume'
  QUARTERLY_ADHOC     VARCHAR2(3)        DEFAULT 'No',
  CREATED_BY          VARCHAR2(100)      NOT NULL,
  CREATED_ON          TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
  UPDATED_BY          VARCHAR2(100),
  UPDATED_ON          TIMESTAMP,
  CONSTRAINT fk_oc_rcl_hdr  FOREIGN KEY (rate_card_id)
    REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
  CONSTRAINT fk_oc_rcl_item FOREIGN KEY (item_id)
    REFERENCES oc_catalogue_item(item_id),
  CONSTRAINT fk_oc_rcl_unit FOREIGN KEY (unit_id)
    REFERENCES oc_catalogue_unit(unit_id),
  CONSTRAINT chk_oc_rcl_rate_type CHECK (rate_type IN
    ('Flat','Slab Incremental','Slab Bulk','Fixed Amount')),
  CONSTRAINT chk_oc_rcl_mbg_flag  CHECK (mbg_applicable      IN ('Yes','No')),
  CONSTRAINT chk_oc_rcl_db_flag   CHECK (deadband_applicable  IN ('Yes','No')),
  CONSTRAINT chk_oc_rcl_db_type   CHECK (deadband_type IS NULL OR deadband_type IN
    ('Flat','Tier Based','Tier Range Based')),
  -- RULE-VB-T05: MBG amount required if MBG = Yes
  CONSTRAINT chk_oc_rcl_mbg_amt   CHECK (mbg_applicable = 'No' OR mbg_amount > 0),
  -- RULE-VB-T04: deadband disabled for slab rate types
  CONSTRAINT chk_oc_rcl_db_slab   CHECK (
     deadband_applicable = 'No'
     OR rate_type NOT IN ('Slab Incremental','Slab Bulk')),
  -- RULE-VB-T06: deadband sub-fields required when deadband = Yes
  CONSTRAINT chk_oc_rcl_db_fields CHECK (
     deadband_applicable = 'No'
     OR (deadband_type IS NOT NULL AND baseline_volume > 0
         AND upside_pct > 0 AND downside_pct > 0)),
  CONSTRAINT chk_oc_rcl_qa_flag   CHECK (quarterly_adhoc IS NULL OR quarterly_adhoc IN ('Yes','No')),
  CONSTRAINT chk_oc_rcl_rev_from  CHECK (revenue_calc_from IS NULL OR revenue_calc_from IN
    ('Baseline Volume','Deadband Volume'))
);

CREATE UNIQUE INDEX uk_oc_rcl_lineno ON oc_rate_card_line(rate_card_id, line_no);
CREATE INDEX ix_oc_rcl_item ON oc_rate_card_line(item_id);
CREATE INDEX ix_oc_rcl_unit ON oc_rate_card_line(unit_id);


PROMPT ============================================================
PROMPT [3/6] OC_RATE_CARD_SLAB -- volume slabs (Slab Incr/Bulk)
PROMPT ============================================================

CREATE TABLE oc_rate_card_slab (
  SLAB_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  LINE_ID      NUMBER             NOT NULL,
  SLAB_NO      NUMBER             NOT NULL,
  VOLUME_FROM  NUMBER(18,4)       NOT NULL,
  VOLUME_TO    NUMBER(18,4),                                  -- NULL = open upper limit
  SLAB_RATE    NUMBER(18,4)       NOT NULL,
  CREATED_BY   VARCHAR2(100)      NOT NULL,
  CREATED_ON   TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
  UPDATED_BY   VARCHAR2(100),
  UPDATED_ON   TIMESTAMP,
  CONSTRAINT fk_oc_slab_line FOREIGN KEY (line_id)
    REFERENCES oc_rate_card_line(line_id) ON DELETE CASCADE,
  -- RULE-VB-T03 partial: Vol To > Vol From when present
  CONSTRAINT chk_oc_slab_range
    CHECK (volume_to IS NULL OR volume_to > volume_from)
);

CREATE UNIQUE INDEX uk_oc_slab_no ON oc_rate_card_slab(line_id, slab_no);


PROMPT ============================================================
PROMPT [4/6] OC_RATE_CARD_TIER -- ARC/RRC deadband tiers
PROMPT ============================================================

CREATE TABLE oc_rate_card_tier (
  TIER_ID               NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  LINE_ID               NUMBER             NOT NULL,
  DIRECTION             VARCHAR2(3)        NOT NULL,          -- ARC | RRC
  TIER_NO               NUMBER             NOT NULL,          -- 0 = tier-0 (4a2), 1..n
  TIER_LABEL            VARCHAR2(30 CHAR)  NOT NULL,
  UNIT_RATE_CHANGE_PCT  NUMBER(6,2)        NOT NULL,
  TIER_UNIT_RATE        NUMBER(18,4),                         -- Tier Based
  TIER_AMOUNT           NUMBER(18,4),                         -- Tier Range Based
  VOLUME_FROM           NUMBER(18,4),
  VOLUME_TO             NUMBER(18,4),
  CREATED_BY            VARCHAR2(100)      NOT NULL,
  CREATED_ON            TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
  UPDATED_BY            VARCHAR2(100),
  UPDATED_ON            TIMESTAMP,
  CONSTRAINT fk_oc_tier_line FOREIGN KEY (line_id)
    REFERENCES oc_rate_card_line(line_id) ON DELETE CASCADE,
  CONSTRAINT chk_oc_tier_dir CHECK (direction IN ('ARC','RRC'))
);

CREATE UNIQUE INDEX uk_oc_tier_no
  ON oc_rate_card_tier(line_id, direction, tier_no);


PROMPT ============================================================
PROMPT [5/6] OC_RATE_CARD_APPROVAL -- audit trail
PROMPT ============================================================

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
    ('Submit','ApproveL1','ApproveL2','Reject','Cancel','Copy'))
);

CREATE INDEX ix_oc_rca_hdr ON oc_rate_card_approval(rate_card_id);


PROMPT ============================================================
PROMPT [6/6] OC_RATE_CARD_HISTORY -- version snapshot on approval
PROMPT ============================================================

CREATE TABLE oc_rate_card_history (
  HISTORY_ID     NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  RATE_CARD_ID   NUMBER             NOT NULL,
  VERSION_NO     NUMBER             NOT NULL,
  SNAPSHOT_JSON  CLOB,                                       -- full RC config at point-in-time
  CREATED_BY     VARCHAR2(100)      NOT NULL,
  CREATED_ON     TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT fk_oc_rch_hdr FOREIGN KEY (rate_card_id)
    REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE
);

CREATE INDEX ix_oc_rch_hdr ON oc_rate_card_history(rate_card_id);


PROMPT >> 02_oc_ratecard_tables.sql complete.

--==============================================================
-- Rollback (commented).
--==============================================================
-- DROP TABLE oc_rate_card_history     CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_rate_card_approval    CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_rate_card_tier        CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_rate_card_slab        CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_rate_card_line        CASCADE CONSTRAINTS PURGE;
-- DROP TABLE oc_rate_card             CASCADE CONSTRAINTS PURGE;
-- DROP SEQUENCE seq_oc_rate_card_num;
