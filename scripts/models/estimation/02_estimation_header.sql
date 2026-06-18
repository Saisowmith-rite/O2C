--==============================================================
-- models/estimation/02_estimation_header.sql
-- O2C Platform — Estimation: Header + Approval + History
--
-- Creates:
--   OC_ESTIMATION          — estimation header (mirrors OC_RATE_CARD pattern)
--   OC_ESTIMATION_APPROVAL — workflow audit trail
--   OC_ESTIMATION_HISTORY  — JSON snapshots on approval
--   seq_oc_estimation_num  — sequence for EST-YYYY-NNNNNN numbers
--   trg_oc_est_number      — trigger to auto-populate ESTIMATION_NUMBER
--
-- Versioning: V0.001 (first draft) → copy → V0.002... → V1.000 (first approval)
--             → copy → V1.001 → V2.000 (second approval) etc.
--
-- Idempotent. Depends on: core/01_master_tables, core/02_rate_card_header,
--                         models/estimation/01_master_tables
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_ESTIMATION — header
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_estimation (
      ESTIMATION_ID         NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_NUMBER     VARCHAR2(40  CHAR),
      ESTIMATION_NAME       VARCHAR2(200 CHAR) NOT NULL,
      CLIENT_ID             NUMBER             NOT NULL,
      OPPORTUNITY_NAME      VARCHAR2(200 CHAR) NOT NULL,
      OPPORTUNITY_ID        VARCHAR2(50  CHAR),
      CONTRACT_NUMBER       VARCHAR2(40  CHAR),
      PROJECT_ID            NUMBER,
      MODEL                 VARCHAR2(30  CHAR) NOT NULL,
      CURRENCY_CODE         VARCHAR2(10  CHAR) NOT NULL,
      RATE_CARD_ID          NUMBER,
      START_DATE            DATE               NOT NULL,
      END_DATE              DATE               NOT NULL,
      TRANSITION_END_DATE   DATE,
      VERSION_NO            VARCHAR2(10  CHAR) DEFAULT 'V0.001' NOT NULL,
      IS_LATEST             CHAR(1)            DEFAULT 'Y'      NOT NULL,
      PARENT_ESTIMATION_ID  NUMBER,
      STATUS                VARCHAR2(20)       DEFAULT 'Draft'  NOT NULL,
      SUBMITTED_BY          VARCHAR2(100),
      SUBMITTED_ON          TIMESTAMP,
      L1_APPROVED_BY        VARCHAR2(100),
      L1_APPROVED_ON        TIMESTAMP,
      L2_APPROVED_BY        VARCHAR2(100),
      L2_APPROVED_ON        TIMESTAMP,
      CANCELLED_BY          VARCHAR2(100),
      CANCELLED_ON          TIMESTAMP,
      REJECTION_REASON      VARCHAR2(500 CHAR),
      NOTES                 VARCHAR2(4000 CHAR),
      CREATED_BY            VARCHAR2(100)      NOT NULL,
      CREATED_ON            TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY            VARCHAR2(100),
      UPDATED_ON            TIMESTAMP,
      CONSTRAINT fk_oc_est_client   FOREIGN KEY (client_id)
        REFERENCES oc_customer(customer_id),
      CONSTRAINT fk_oc_est_ccy      FOREIGN KEY (currency_code)
        REFERENCES oc_currency(currency_code),
      CONSTRAINT fk_oc_est_rc       FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id),
      CONSTRAINT fk_oc_est_parent   FOREIGN KEY (parent_estimation_id)
        REFERENCES oc_estimation(estimation_id),
      CONSTRAINT chk_oc_est_model   CHECK (model IN
        ('Volume','Labor / T&M','Capacity','Milestone')),
      CONSTRAINT chk_oc_est_status  CHECK (status IN
        ('Draft','PendingL1','PendingL2','Approved','Rejected','Cancelled')),
      CONSTRAINT chk_oc_est_latest  CHECK (is_latest IN ('Y','N')),
      CONSTRAINT chk_oc_est_dates   CHECK (end_date >= start_date),
      CONSTRAINT chk_oc_est_trans   CHECK (transition_end_date IS NULL
        OR (transition_end_date > start_date AND transition_end_date <= end_date))
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_estimation.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_estimation already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_client ON oc_estimation(client_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_status ON oc_estimation(status)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_model ON oc_estimation(model)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_parent ON oc_estimation(parent_estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_est_rc ON oc_estimation(rate_card_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

-- Sequence + trigger for EST-YYYY-NNNNNN (mirrors trg_oc_rc_number pattern)
BEGIN
  EXECUTE IMMEDIATE
    'CREATE SEQUENCE seq_oc_estimation_num START WITH 100001 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_oc_est_number
BEFORE INSERT ON oc_estimation
FOR EACH ROW
BEGIN
  IF :NEW.estimation_number IS NULL THEN
    -- Versioned copy: reuse the parent's business number (same estimation,
    -- new version). Only a brand-new estimation gets a freshly minted number.
    IF :NEW.parent_estimation_id IS NOT NULL THEN
      BEGIN
        SELECT estimation_number
          INTO :NEW.estimation_number
          FROM oc_estimation
         WHERE estimation_id = :NEW.parent_estimation_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        :NEW.estimation_number := NULL;
      END;
    END IF;

    IF :NEW.estimation_number IS NULL THEN
      :NEW.estimation_number :=
        'EST-' || TO_CHAR(SYSDATE, 'YYYY') || '-' || seq_oc_estimation_num.NEXTVAL;
    END IF;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_ESTIMATION_APPROVAL — workflow audit trail
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_estimation_approval (
      APPROVAL_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID NUMBER             NOT NULL,
      ACTION        VARCHAR2(20  CHAR) NOT NULL,
      PREV_STATUS   VARCHAR2(20),
      NEW_STATUS    VARCHAR2(20),
      PERFORMED_BY  VARCHAR2(100)      NOT NULL,
      PERFORMED_ON  TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      COMMENTS      VARCHAR2(1000 CHAR),
      CONSTRAINT fk_oc_esta_hdr    FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_esta_action CHECK (action IN
        ('Submit','ApproveL1','ApproveL2','Reject','Cancel','Copy'))
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_estimation_approval.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_estimation_approval already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_esta_hdr ON oc_estimation_approval(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [3/3] OC_ESTIMATION_HISTORY — version snapshots on approval
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_estimation_history (
      HISTORY_ID    NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID NUMBER             NOT NULL,
      VERSION_NO    VARCHAR2(10  CHAR) NOT NULL,
      SNAPSHOT_JSON CLOB,
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_esth_hdr FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_estimation_history.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_estimation_history already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_esth_hdr ON oc_estimation_history(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT >> models/estimation/02_estimation_header.sql complete.
PROMPT >> Tables: OC_ESTIMATION, OC_ESTIMATION_APPROVAL, OC_ESTIMATION_HISTORY
PROMPT >> Sequence: seq_oc_estimation_num  Trigger: trg_oc_est_number
