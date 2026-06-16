--==============================================================
-- core/02_rate_card_header.sql
-- O2C Platform — Rate Card Header + Approval/History Tables
--
-- Creates: OC_RATE_CARD, OC_RATE_CARD_APPROVAL, OC_RATE_CARD_HISTORY
--
-- Clean final state — incorporates all legacy patches:
--   02 (base), 14 (effective dates), 26 (remove client_name),
--   30 (audit cols already in base), 32 (revenue_model),
--   33 (uom + estimated_revenue + contract dates)
--
-- Note: OC_RATE_CARD_LINE / SLAB / TIER are Volume-model-specific
-- and live in models/volume/01_tables.sql.
--
-- Depends on: core/01_master_tables.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_RATE_CARD — header
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rate_card (
      RATE_CARD_ID          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_NUMBER      VARCHAR2(40 CHAR),                    -- auto RC-YYYY-NNNNNN
      CLIENT_ID             NUMBER             NOT NULL,          -- FK -> OC_CUSTOMER
      OPPORTUNITY_NAME      VARCHAR2(125 CHAR) NOT NULL,
      OPPORTUNITY_ID        VARCHAR2(50 CHAR),
      CURRENCY_CODE         VARCHAR2(10 CHAR)  NOT NULL,
      CONTRACT_NUMBER       VARCHAR2(40 CHAR),
      REVENUE_MODEL         VARCHAR2(30)       DEFAULT 'Volume' NOT NULL,
      UOM                   VARCHAR2(20 CHAR),                    -- Hourly/Daily/Weekly/Fortnightly/Monthly/Yearly
      ESTIMATED_REVENUE     NUMBER(18,2),
      CONTRACT_START_DATE   DATE,
      CONTRACT_END_DATE     DATE,
      EFFECTIVE_START_DATE  DATE,
      EFFECTIVE_END_DATE    DATE,
      STATUS                VARCHAR2(20)       DEFAULT 'Draft' NOT NULL,
      VERSION_NO            NUMBER             DEFAULT 1 NOT NULL,
      SUBMITTED_BY          VARCHAR2(100),
      SUBMITTED_ON          TIMESTAMP,
      L1_APPROVED_BY        VARCHAR2(100),
      L1_APPROVED_ON        TIMESTAMP,
      L2_APPROVED_BY        VARCHAR2(100),
      L2_APPROVED_ON        TIMESTAMP,
      CANCELLED_BY          VARCHAR2(100),
      CANCELLED_ON          TIMESTAMP,
      REJECTION_REASON      VARCHAR2(500 CHAR),
      CREATED_BY            VARCHAR2(100)      NOT NULL,
      CREATED_ON            TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY            VARCHAR2(100),
      UPDATED_ON            TIMESTAMP,
      CONSTRAINT chk_oc_rc_status CHECK (status IN
        ('Draft','PendingL1','PendingL2','Approved','Rejected','Cancelled')),
      CONSTRAINT chk_oc_rc_rev_model CHECK (revenue_model IN
        ('Volume','Labor / T&M','Capacity','Milestone')),
      CONSTRAINT chk_oc_rc_uom CHECK (uom IS NULL OR uom IN
        ('Hourly','Daily','Weekly','Fortnightly','Monthly','Yearly')),
      CONSTRAINT chk_oc_rc_contract_dates CHECK (contract_end_date IS NULL
                                               OR contract_end_date > contract_start_date),
      CONSTRAINT chk_oc_rc_eff_dates CHECK (effective_end_date IS NULL
                                          OR effective_end_date > effective_start_date),
      CONSTRAINT fk_oc_rc_client FOREIGN KEY (client_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_rc_currency FOREIGN KEY (currency_code)
        REFERENCES oc_currency(currency_code)
    )
  ]';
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
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rc_model ON oc_rate_card(revenue_model)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/

-- Sequence + trigger for human-readable RC-YYYY-NNNNNN
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_oc_rate_card_num START WITH 100001 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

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
PROMPT [2/3] OC_RATE_CARD_APPROVAL — workflow audit trail
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rate_card_approval (
      APPROVAL_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER             NOT NULL,
      ACTION        VARCHAR2(20 CHAR)  NOT NULL,
      PREV_STATUS   VARCHAR2(20),
      NEW_STATUS    VARCHAR2(20),
      PERFORMED_BY  VARCHAR2(100)      NOT NULL,
      PERFORMED_ON  TIMESTAMP          DEFAULT SYSTIMESTAMP,
      COMMENTS      VARCHAR2(1000 CHAR),
      CONSTRAINT fk_oc_rca_hdr FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_rca_action CHECK (action IN
        ('Submit','ApproveL1','ApproveL2','Reject','Cancel','Copy'))
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rca_hdr ON oc_rate_card_approval(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/


PROMPT ============================================================
PROMPT [3/3] OC_RATE_CARD_HISTORY — version snapshot on approval
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rate_card_history (
      HISTORY_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER             NOT NULL,
      VERSION_NO    NUMBER             NOT NULL,
      SNAPSHOT_JSON CLOB,
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_rch_hdr FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE
    )
  ]';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_rch_hdr ON oc_rate_card_history(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF; END;
/


PROMPT >> core/02_rate_card_header.sql complete.
PROMPT >> Tables: OC_RATE_CARD, OC_RATE_CARD_APPROVAL, OC_RATE_CARD_HISTORY
