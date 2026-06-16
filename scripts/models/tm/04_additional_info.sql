--==============================================================
-- models/tm/04_additional_info.sql
-- O2C Platform — T&M Additional Info Tables
--
-- Creates:
--   OC_RC_TM_INFO      — one per T&M RC (scope, SLA, notes)
--   OC_RC_TM_COLA      — per country per period COLA escalation
--   OC_RC_TM_DISCOUNT  — volume discount slabs
--
-- Idempotent. Depends on: core/02, models/tm/03.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/3] OC_RC_TM_INFO
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_tm_info (
      INFO_ID             NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID        NUMBER              NOT NULL,
      SCOPE_OF_WORK       VARCHAR2(4000 CHAR),
      SLA_TERMS           VARCHAR2(4000 CHAR),
      PAYMENT_TERMS       VARCHAR2(500  CHAR),
      NOTICE_PERIOD_DAYS  NUMBER(5),
      GOVERNING_LAW       VARCHAR2(200  CHAR),
      NOTES               VARCHAR2(4000 CHAR),
      CREATED_BY          VARCHAR2(100)       NOT NULL,
      CREATED_ON          TIMESTAMP           DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY          VARCHAR2(100),
      UPDATED_ON          TIMESTAMP,
      CONSTRAINT fk_oc_tmi_hdr FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT uk_oc_tmi_rc  UNIQUE (rate_card_id)
    )]';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_tm_info.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_tm_info already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_RC_TM_COLA
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_tm_cola (
      COLA_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER             NOT NULL,
      COUNTRY       VARCHAR2(50  CHAR) NOT NULL,
      COLA_PCT      NUMBER(6,3)        NOT NULL,
      EFFECTIVE_FROM DATE              NOT NULL,
      EFFECTIVE_TO   DATE,
      NOTES         VARCHAR2(1000 CHAR),
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_cola_hdr     FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_cola_country FOREIGN KEY (country)
        REFERENCES oc_country(country_name),
      CONSTRAINT chk_oc_cola_pct    CHECK (cola_pct >= 0),
      CONSTRAINT chk_oc_cola_dates  CHECK (effective_to IS NULL
                                        OR effective_to > effective_from),
      CONSTRAINT uk_oc_cola         UNIQUE (rate_card_id, country, effective_from)
    )]';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_cola_rc ON oc_rc_tm_cola(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_tm_cola.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_tm_cola already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/3] OC_RC_TM_DISCOUNT
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_tm_discount (
      DISCOUNT_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER       NOT NULL,
      SLAB_NO       NUMBER       NOT NULL,
      HOURS_FROM    NUMBER(10,2) NOT NULL,
      HOURS_TO      NUMBER(10,2),
      DISCOUNT_PCT  NUMBER(6,3)  NOT NULL,
      CREATED_BY    VARCHAR2(100) NOT NULL,
      CREATED_ON    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_disc_hdr   FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_disc_pct  CHECK (discount_pct >= 0 AND discount_pct <= 100),
      CONSTRAINT chk_oc_disc_hrs  CHECK (hours_to IS NULL OR hours_to > hours_from),
      CONSTRAINT uk_oc_disc_slab  UNIQUE (rate_card_id, slab_no)
    )]';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_disc_rc ON oc_rc_tm_discount(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_tm_discount.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_tm_discount already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/tm/04_additional_info.sql complete.
