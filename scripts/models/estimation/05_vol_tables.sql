--==============================================================
-- models/estimation/05_vol_tables.sql
-- O2C Platform — Estimation: Volume Lines (Volume model only)
--
-- Creates:
--   OC_EST_VOL_LINE    — volume line items linked to RC billing config
--   OC_EST_VOL_MONTHLY — monthly estimated volume and computed revenue
--
-- Design decision: Billing configuration (rate type, slabs, deadband, MBG)
-- is NOT snapshotted here. It is read from OC_RC_VOL_LINE / SLAB / TIER at
-- calculation time via pkg_oc_calc.compute_line. RATE_CARD_LINE_ID NOT NULL
-- is the sole link — the approved, version-locked RC is the source of truth.
--
-- EST_REVENUE is computed server-side and stored at Save/Submit/Approve.
-- Actual volume and actual revenue are never populated in estimation.
--
-- Idempotent. Depends on: 02_estimation_header, core/01_master_tables,
--                         models/volume/01_tables
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] OC_EST_VOL_LINE
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_vol_line (
      LINE_ID           NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      ESTIMATION_ID     NUMBER         NOT NULL,
      LINE_NO           NUMBER         NOT NULL,
      ITEM_ID           NUMBER         NOT NULL,
      UNIT_ID           NUMBER         NOT NULL,
      RATE_CARD_LINE_ID NUMBER         NOT NULL,
      MONTHLY_ESTIMATED_VOLUME NUMBER(18,4),         -- typed list-cell volume (display only; months hold the real data)
      IS_ACTIVE         CHAR(1)        DEFAULT 'Y' NOT NULL,
      CREATED_BY        VARCHAR2(100)  NOT NULL,
      CREATED_ON        TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY        VARCHAR2(100),
      UPDATED_ON        TIMESTAMP,
      CONSTRAINT fk_oc_evol_est     FOREIGN KEY (estimation_id)
        REFERENCES oc_estimation(estimation_id) ON DELETE CASCADE,
      CONSTRAINT fk_oc_evol_item    FOREIGN KEY (item_id)
        REFERENCES oc_catalogue_item(item_id),
      CONSTRAINT fk_oc_evol_unit    FOREIGN KEY (unit_id)
        REFERENCES oc_catalogue_unit(unit_id),
      CONSTRAINT fk_oc_evol_rcl     FOREIGN KEY (rate_card_line_id)
        REFERENCES oc_rc_vol_line(line_id),
      CONSTRAINT chk_oc_evol_active CHECK (is_active IN ('Y','N')),
      CONSTRAINT uk_oc_evol_lineno  UNIQUE (estimation_id, line_no)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_vol_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_vol_line already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_evol_est ON oc_est_vol_line(estimation_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/
BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_evol_rcl ON oc_est_vol_line(rate_card_line_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/


PROMPT ============================================================
PROMPT [2/2] OC_EST_VOL_MONTHLY
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE q'[
    CREATE TABLE oc_est_vol_monthly (
      MONTHLY_ID   NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
      LINE_ID      NUMBER         NOT NULL,
      PERIOD_YEAR  NUMBER(4)      NOT NULL,
      PERIOD_MONTH NUMBER(2)      NOT NULL,
      MONTH_INDEX  NUMBER         NOT NULL,
      EST_VOLUME   NUMBER(18,4),
      EST_REVENUE  NUMBER(18,2),
      CREATED_BY   VARCHAR2(100)  NOT NULL,
      CREATED_ON   TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
      UPDATED_BY   VARCHAR2(100),
      UPDATED_ON   TIMESTAMP,
      CONSTRAINT fk_oc_evolm_line   FOREIGN KEY (line_id)
        REFERENCES oc_est_vol_line(line_id) ON DELETE CASCADE,
      CONSTRAINT chk_oc_evolm_month CHECK (period_month BETWEEN 1 AND 12),
      CONSTRAINT chk_oc_evolm_year  CHECK (period_year > 2000),
      CONSTRAINT chk_oc_evolm_vol   CHECK (est_volume IS NULL OR est_volume >= 0),
      CONSTRAINT uk_oc_evolm_period UNIQUE (line_id, period_year, period_month)
    )
  ]';
  DBMS_OUTPUT.PUT_LINE('Created oc_est_vol_monthly.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -955 THEN
    DBMS_OUTPUT.PUT_LINE('oc_est_vol_monthly already exists — skipped.');
  ELSE RAISE; END IF;
END;
/

BEGIN EXECUTE IMMEDIATE 'CREATE INDEX ix_oc_evolm_line ON oc_est_vol_monthly(line_id)';
EXCEPTION WHEN OTHERS THEN IF SQLCODE = -955 THEN NULL; ELSE RAISE; END IF;
END;
/

PROMPT >> models/estimation/05_vol_tables.sql complete.
PROMPT >> Tables: OC_EST_VOL_LINE, OC_EST_VOL_MONTHLY
