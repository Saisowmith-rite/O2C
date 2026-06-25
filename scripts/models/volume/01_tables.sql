--==============================================================
-- models/volume/01_tables.sql
-- O2C Platform — Volume Billing Model Tables
--
-- Creates:
--   OC_RC_VOL_LINE          — rate card lines (item/unit/rate-type)
--   OC_RC_VOL_SLAB          — volume slabs (Slab Incr/Bulk)
--   OC_RC_VOL_TIER          — ARC/RRC deadband tiers
--   OC_RC_VOL_LINE_LOCATION — multi-select locations per line (FK -> OC_COUNTRY)
--
-- Also adds the deferred FK:
--   OC_REVENUE_CALC_LINE.rate_card_line_id → OC_RC_VOL_LINE(line_id)
--
-- Final state from legacy: 02, patches 14, 21, 30, 36.
-- Idempotent. Depends on: core/01-03.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/4] OC_RC_VOL_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_line (
      LINE_ID              NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      RATE_CARD_ID         NUMBER             NOT NULL,
      LINE_NO              NUMBER             NOT NULL,
      ITEM_ID              NUMBER             NOT NULL,
      UNIT_ID              NUMBER             NOT NULL,
      RATE_TYPE            VARCHAR2(30  CHAR) NOT NULL,
      RATE                 NUMBER(18,4),
      FIXED_AMOUNT         NUMBER(18,4),
      MBG_APPLICABLE       VARCHAR2(3)        DEFAULT 'No' NOT NULL,
      MBG_AMOUNT           NUMBER(18,4),
      DEADBAND_APPLICABLE  VARCHAR2(3)        DEFAULT 'No' NOT NULL,
      DEADBAND_TYPE        VARCHAR2(30  CHAR),
      BASELINE_VOLUME      NUMBER(18,4),
      UPSIDE_PCT           NUMBER(5,2),
      DOWNSIDE_PCT         NUMBER(5,2),
      ARC_UNIT_RATE        NUMBER(18,4),
      RRC_UNIT_RATE        NUMBER(18,4),
      REVENUE_CALC_FROM    VARCHAR2(30  CHAR),
      QUARTERLY_ADHOC      VARCHAR2(3)        DEFAULT 'No',
      EFFECTIVE_START_DATE DATE,
      EFFECTIVE_END_DATE   DATE,
      LOCATION             VARCHAR2(1000 CHAR),                  -- comma-joined country names
      CREATED_BY           VARCHAR2(100)      NOT NULL,
      CREATED_ON           TIMESTAMP          DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY           VARCHAR2(100),
      UPDATED_ON           TIMESTAMP,
      CONSTRAINT fk_oc_rcl_hdr  FOREIGN KEY (rate_card_id)
        REFERENCES oc_rate_card(rate_card_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_rcl_item FOREIGN KEY (item_id)
        REFERENCES oc_catalogue_item(item_id),
      CONSTRAINT fk_oc_rcl_unit FOREIGN KEY (unit_id)
        REFERENCES oc_catalogue_unit(unit_id),
      CONSTRAINT chk_oc_rcl_rate_type CHECK (rate_type IN
        ('Flat','Slab Incremental','Slab Bulk','Fixed Amount')),
      CONSTRAINT chk_oc_rcl_mbg_flag  CHECK (mbg_applicable     IN ('Yes','No')),
      CONSTRAINT chk_oc_rcl_db_flag   CHECK (deadband_applicable IN ('Yes','No')),
      CONSTRAINT chk_oc_rcl_db_type   CHECK (deadband_type IS NULL OR deadband_type IN
        ('Flat','Tier Based','Tier Range Based')),
      CONSTRAINT chk_oc_rcl_mbg_amt   CHECK (mbg_applicable = 'No' OR mbg_amount > 0),
      CONSTRAINT chk_oc_rcl_db_slab   CHECK (
        deadband_applicable = 'No'
        OR rate_type NOT IN ('Slab Incremental','Slab Bulk')),
      CONSTRAINT chk_oc_rcl_db_fields CHECK (
        deadband_applicable = 'No'
        OR (deadband_type IS NOT NULL AND baseline_volume > 0
            AND upside_pct > 0 AND downside_pct > 0)),
      CONSTRAINT chk_oc_rcl_qa_flag   CHECK (quarterly_adhoc IS NULL
        OR quarterly_adhoc IN ('Yes','No')),
      CONSTRAINT chk_oc_rcl_rev_from  CHECK (revenue_calc_from IS NULL
        OR revenue_calc_from IN ('Baseline Volume','Deadband Volume'))
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_rcl_lineno ON oc_rc_vol_line(rate_card_id, line_no)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_rcl_item ON oc_rc_vol_line(item_id)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_rcl_unit ON oc_rc_vol_line(unit_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_line already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [2/4] OC_RC_VOL_SLAB
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_slab (
      SLAB_ID      NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID      NUMBER        NOT NULL,
      SLAB_NO      NUMBER        NOT NULL,
      VOLUME_FROM  NUMBER(18,4)  NOT NULL,
      VOLUME_TO    NUMBER(18,4),
      SLAB_RATE    NUMBER(18,4)  NOT NULL,
      CREATED_BY   VARCHAR2(100) NOT NULL,
      CREATED_ON   TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY   VARCHAR2(100),
      UPDATED_ON   TIMESTAMP,
      CONSTRAINT fk_oc_slab_line FOREIGN KEY (line_id)
        REFERENCES oc_rc_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_slab_range
        CHECK (volume_to IS NULL OR volume_to > volume_from)
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_slab_no ON oc_rc_vol_slab(line_id, slab_no)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_slab.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_slab already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [3/4] OC_RC_VOL_TIER
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_tier (
      TIER_ID               NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID               NUMBER        NOT NULL,
      DIRECTION             VARCHAR2(3)   NOT NULL,
      TIER_NO               NUMBER        NOT NULL,
      TIER_LABEL            VARCHAR2(30 CHAR)  NOT NULL,
      UNIT_RATE_CHANGE_PCT  NUMBER(6,2)   NOT NULL,
      TIER_UNIT_RATE        NUMBER(18,4),
      TIER_AMOUNT           NUMBER(18,4),
      VOLUME_FROM           NUMBER(18,4),
      VOLUME_TO             NUMBER(18,4),
      CREATED_BY            VARCHAR2(100) NOT NULL,
      CREATED_ON            TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY            VARCHAR2(100),
      UPDATED_ON            TIMESTAMP,
      CONSTRAINT fk_oc_tier_line FOREIGN KEY (line_id)
        REFERENCES oc_rc_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_tier_dir CHECK (direction IN ('ARC','RRC'))
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_tier_no ON oc_rc_vol_tier(line_id, direction, tier_no)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_tier.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_tier already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [4/5] OC_RC_VOL_LINE_LOCATION — multi-select locations per line
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_rc_vol_line_location (
      LINE_LOCATION_ID NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID          NUMBER        NOT NULL,
      COUNTRY_ID       NUMBER        NOT NULL,
      CREATED_BY       VARCHAR2(100) NOT NULL,
      CREATED_ON       TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
      CONSTRAINT fk_oc_rcll_line    FOREIGN KEY (line_id)
        REFERENCES oc_rc_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_rcll_country FOREIGN KEY (country_id)
        REFERENCES oc_country(country_id)
    )]';
  EXECUTE IMMEDIATE
    'CREATE UNIQUE INDEX uk_oc_rcll_line_ctry ON oc_rc_vol_line_location(line_id, country_id)';
  EXECUTE IMMEDIATE
    'CREATE INDEX ix_oc_rcll_country ON oc_rc_vol_line_location(country_id)';
  DBMS_OUTPUT.PUT_LINE('Created oc_rc_vol_line_location.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-955, -2264) THEN
    DBMS_OUTPUT.PUT_LINE('oc_rc_vol_line_location already exists (or constraints already defined) — skipped.');
  ELSE RAISE;
  END IF;
END;
/


PROMPT ============================================================
PROMPT [5/5] Deferred FK: OC_REVENUE_CALC_LINE → OC_RC_VOL_LINE
PROMPT ============================================================

-- rate_card_line_id in core/03 has no FK (model tables didn't exist yet).
-- Vol model is the first to define a line table so we add it here.
BEGIN
  EXECUTE IMMEDIATE q'[
    ALTER TABLE oc_revenue_calc_line
      ADD CONSTRAINT fk_oc_rcline_volline
          FOREIGN KEY (rate_card_line_id)
          REFERENCES oc_rc_vol_line(line_id)]';
  DBMS_OUTPUT.PUT_LINE('Added FK fk_oc_rcline_volline.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE IN (-2264, -2261) THEN
    DBMS_OUTPUT.PUT_LINE('FK fk_oc_rcline_volline already exists — skipped.');
  ELSE RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> models/volume/01_tables.sql complete.
