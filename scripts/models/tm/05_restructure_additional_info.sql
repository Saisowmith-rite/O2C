--==============================================================
-- models/tm/05_restructure_additional_info.sql
-- O2C Platform — Model-Agnostic Additional Info Tables
--
-- Creates three new shared tables (no _tm_ prefix) that replace
-- oc_rc_tm_info, oc_rc_tm_cola, oc_rc_tm_discount and
-- oc_rc_additional_info for ALL revenue models except Volume Billing:
--
--   OC_RC_INFO      — flat single-value fields per rate card
--   OC_RC_COLA      — COLA entries (N rows per rate card)
--   OC_RC_DISCOUNT  — volume discount slabs (N rows per rate card)
--
-- Old tables are left intact for now — migrate data, then drop
-- separately once confirmed.
--
-- Idempotent. Depends on: core/02_rate_card_header.sql
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON


PROMPT ============================================================
PROMPT [1/3] OC_RC_INFO
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_info (
      INFO_ID                   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID              NUMBER         NOT NULL,
      -- Flat Discount
      FLAT_DISCOUNT_ONSITE      NUMBER(6,3),
      FLAT_DISCOUNT_OFFSHORE    NUMBER(6,3),
      -- Volume Discount
      VOL_DISCOUNT_APPLICABLE   VARCHAR2(3)    DEFAULT 'No'  NOT NULL,
      DISCOUNT_FREQUENCY        VARCHAR2(20),
      VOL_DISCOUNT_TYPE         VARCHAR2(30)   DEFAULT 'Flat Rate',
      VOL_FLAT_DISCOUNT         NUMBER(6,3),
      -- Capped Hours
      CAPPED_HOURS_ONSITE       NUMBER(10,2),
      CAPPED_HOURS_OFFSHORE     NUMBER(10,2),
      -- Billing Cap (one per RC, period driven by UOM)
      BILLING_CAP_PERIOD        VARCHAR2(20),
      BILLING_CAP_DAY_AMT       NUMBER(18,4),
      BILLING_CAP_WEEK_AMT      NUMBER(18,4),
      BILLING_CAP_FORTNIGHT_AMT NUMBER(18,4),
      BILLING_CAP_MONTH_AMT     NUMBER(18,4),
      BILLING_CAP_YEAR_AMT      NUMBER(18,4),
      -- Allowances
      OVERTIME_APPLICABLE       VARCHAR2(3)    DEFAULT 'No'  NOT NULL,
      SHIFT_APPLICABLE          VARCHAR2(3)    DEFAULT 'No'  NOT NULL,
      LEAVE_LOSS_COVERAGE       VARCHAR2(3)    DEFAULT 'No'  NOT NULL,
      -- Audit
      CREATED_BY                VARCHAR2(100)  NOT NULL,
      CREATED_ON                TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY                VARCHAR2(100),
      UPDATED_ON                TIMESTAMP,
      CONSTRAINT fk_oc_rci_hdr   FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT uk_oc_rci_rc    UNIQUE (rate_card_id),
      CONSTRAINT chk_oc_rci_vda  CHECK (vol_discount_applicable IN ('Yes','No')),
      CONSTRAINT chk_oc_rci_df   CHECK (discount_frequency IN ('Quarterly','Half-yearly','Yearly')),
      CONSTRAINT chk_oc_rci_vdt  CHECK (vol_discount_type IN ('Flat Rate','Slab Incremental','Slab Bulk')),
      CONSTRAINT chk_oc_rci_bcp  CHECK (billing_cap_period IN ('Day','Week','Fortnight','Month','Year')),
      CONSTRAINT chk_oc_rci_ot   CHECK (overtime_applicable IN ('Yes','No')),
      CONSTRAINT chk_oc_rci_sh   CHECK (shift_applicable IN ('Yes','No')),
      CONSTRAINT chk_oc_rci_llc  CHECK (leave_loss_coverage IN ('Yes','No'))
    )]';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_info.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_info already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/3] OC_RC_COLA
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_cola (
      COLA_ID       NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER             NOT NULL,
      COUNTRY       VARCHAR2(50  CHAR) NOT NULL,
      COLA_PCT      NUMBER(6,3)        NOT NULL,
      DESCRIPTION   VARCHAR2(500 CHAR),
      FROM_DATE     DATE               NOT NULL,
      TO_DATE       DATE,
      CREATED_BY    VARCHAR2(100)      NOT NULL,
      CREATED_ON    TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_cola2_hdr  FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_cola2_pct CHECK (cola_pct >= 0),
      CONSTRAINT chk_oc_cola2_dt  CHECK (to_date IS NULL OR to_date > from_date)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_cola2_rc ON oc_rc_cola(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_cola.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_cola already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/3] OC_RC_DISCOUNT
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_discount (
      DISCOUNT_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID  NUMBER        NOT NULL,
      SLAB_NO       NUMBER        NOT NULL,
      REVENUE_FROM  NUMBER(18,4)  NOT NULL,
      REVENUE_TO    NUMBER(18,4),
      DISCOUNT_PCT  NUMBER(6,3)   NOT NULL,
      CREATED_BY    VARCHAR2(100) NOT NULL,
      CREATED_ON    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY    VARCHAR2(100),
      UPDATED_ON    TIMESTAMP,
      CONSTRAINT fk_oc_disc2_hdr  FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_disc2_pct CHECK (discount_pct >= 0 AND discount_pct <= 100),
      CONSTRAINT chk_oc_disc2_rev CHECK (revenue_to IS NULL OR revenue_to > revenue_from),
      CONSTRAINT uk_oc_disc2_slab UNIQUE (rate_card_id, slab_no)
    )]';
  EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_disc2_rc ON oc_rc_discount(rate_card_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_discount.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_discount already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [4/4] Migrate data from oc_rc_additional_info JSON
PROMPT ============================================================

DECLARE
  l_migrated NUMBER := 0;
  l_failed   NUMBER := 0;
BEGIN
  FOR r IN (SELECT rate_card_id, info_json FROM oc_rc_additional_info) LOOP
    DECLARE
      j   CLOB   := r.info_json;
      rid NUMBER := r.rate_card_id;
      l_cnt NUMBER;
    BEGIN
      -- 1. UPSERT oc_rc_info
      SELECT COUNT(*) INTO l_cnt FROM oc_rc_info WHERE rate_card_id = rid;
      IF l_cnt > 0 THEN
        UPDATE oc_rc_info SET
          flat_discount_onsite      = TO_NUMBER(JSON_VALUE(j, '$.flatDiscountOnsite')),
          flat_discount_offshore    = TO_NUMBER(JSON_VALUE(j, '$.flatDiscountOffshore')),
          vol_discount_applicable   = NVL(JSON_VALUE(j, '$.volDiscountApplicable'),  'No'),
          discount_frequency        = JSON_VALUE(j, '$.discountFrequency'),
          vol_discount_type         = NVL(JSON_VALUE(j, '$.volDiscountType'),         'Flat Rate'),
          vol_flat_discount         = TO_NUMBER(JSON_VALUE(j, '$.volFlatDiscount')),
          capped_hours_onsite       = TO_NUMBER(JSON_VALUE(j, '$.cappedHoursOnsite')),
          capped_hours_offshore     = TO_NUMBER(JSON_VALUE(j, '$.cappedHoursOffshore')),
          billing_cap_period        = JSON_VALUE(j, '$.billingCapPeriod'),
          billing_cap_day_amt       = TO_NUMBER(JSON_VALUE(j, '$.billingCapDayAmt')),
          billing_cap_week_amt      = TO_NUMBER(JSON_VALUE(j, '$.billingCapWeekAmt')),
          billing_cap_fortnight_amt = TO_NUMBER(JSON_VALUE(j, '$.billingCapFortnightAmt')),
          billing_cap_month_amt     = TO_NUMBER(JSON_VALUE(j, '$.billingCapMonthAmt')),
          billing_cap_year_amt      = TO_NUMBER(JSON_VALUE(j, '$.billingCapYearAmt')),
          overtime_applicable       = NVL(JSON_VALUE(j, '$.overtimeApplicable'),      'No'),
          shift_applicable          = NVL(JSON_VALUE(j, '$.shiftApplicable'),          'No'),
          leave_loss_coverage       = NVL(JSON_VALUE(j, '$.leaveLossCoverage'),        'No'),
          updated_by = 'MIGRATION', updated_on = SYSTIMESTAMP
        WHERE rate_card_id = rid;
      ELSE
        INSERT INTO oc_rc_info (
          rate_card_id, flat_discount_onsite, flat_discount_offshore,
          vol_discount_applicable, discount_frequency, vol_discount_type, vol_flat_discount,
          capped_hours_onsite, capped_hours_offshore,
          billing_cap_period, billing_cap_day_amt, billing_cap_week_amt,
          billing_cap_fortnight_amt, billing_cap_month_amt, billing_cap_year_amt,
          overtime_applicable, shift_applicable, leave_loss_coverage, created_by
        ) VALUES (
          rid,
          TO_NUMBER(JSON_VALUE(j, '$.flatDiscountOnsite')),
          TO_NUMBER(JSON_VALUE(j, '$.flatDiscountOffshore')),
          NVL(JSON_VALUE(j, '$.volDiscountApplicable'),  'No'),
          JSON_VALUE(j, '$.discountFrequency'),
          NVL(JSON_VALUE(j, '$.volDiscountType'),        'Flat Rate'),
          TO_NUMBER(JSON_VALUE(j, '$.volFlatDiscount')),
          TO_NUMBER(JSON_VALUE(j, '$.cappedHoursOnsite')),
          TO_NUMBER(JSON_VALUE(j, '$.cappedHoursOffshore')),
          JSON_VALUE(j, '$.billingCapPeriod'),
          TO_NUMBER(JSON_VALUE(j, '$.billingCapDayAmt')),
          TO_NUMBER(JSON_VALUE(j, '$.billingCapWeekAmt')),
          TO_NUMBER(JSON_VALUE(j, '$.billingCapFortnightAmt')),
          TO_NUMBER(JSON_VALUE(j, '$.billingCapMonthAmt')),
          TO_NUMBER(JSON_VALUE(j, '$.billingCapYearAmt')),
          NVL(JSON_VALUE(j, '$.overtimeApplicable'),     'No'),
          NVL(JSON_VALUE(j, '$.shiftApplicable'),        'No'),
          NVL(JSON_VALUE(j, '$.leaveLossCoverage'),      'No'),
          'MIGRATION'
        );
      END IF;

      -- 2. Replace COLA entries
      DELETE FROM oc_rc_cola WHERE rate_card_id = rid;
      INSERT INTO oc_rc_cola (rate_card_id, country, cola_pct, description, from_date, to_date, created_by)
      SELECT rid, country, cola_pct,
             description,
             TO_DATE(from_date, 'YYYY-MM-DD'),
             CASE WHEN to_date IS NOT NULL THEN TO_DATE(to_date, 'YYYY-MM-DD') END,
             'MIGRATION'
      FROM JSON_TABLE(j, '$.colaEntries[*]' COLUMNS (
        country     VARCHAR2(50)   PATH '$.country',
        cola_pct    NUMBER         PATH '$.colaPercent',
        description VARCHAR2(500)  PATH '$.description',
        from_date   VARCHAR2(20)   PATH '$.fromDate',
        to_date     VARCHAR2(20)   PATH '$.toDate'
      ))
      WHERE country IS NOT NULL AND cola_pct IS NOT NULL AND from_date IS NOT NULL;

      -- 3. Replace discount slabs
      DELETE FROM oc_rc_discount WHERE rate_card_id = rid;
      INSERT INTO oc_rc_discount (rate_card_id, slab_no, revenue_from, revenue_to, discount_pct, created_by)
      SELECT rid,
             ROW_NUMBER() OVER (ORDER BY revenue_from),
             revenue_from, revenue_to, discount_pct, 'MIGRATION'
      FROM JSON_TABLE(j, '$.volSlabEntries[*]' COLUMNS (
        revenue_from NUMBER PATH '$.revenueFrom',
        revenue_to   NUMBER PATH '$.revenueTo',
        discount_pct NUMBER PATH '$.discountPct'
      ))
      WHERE revenue_from IS NOT NULL AND discount_pct IS NOT NULL;

      l_migrated := l_migrated + 1;

    EXCEPTION WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('FAILED rate_card_id=' || rid || ': ' || SQLERRM);
      l_failed := l_failed + 1;
    END;
  END LOOP;

  COMMIT;
  DBMS_OUTPUT.PUT_LINE('Migration complete. Migrated: ' || l_migrated || '  Failed: ' || l_failed);
END;
/

COMMIT;

PROMPT >> models/tm/05_restructure_additional_info.sql complete.
