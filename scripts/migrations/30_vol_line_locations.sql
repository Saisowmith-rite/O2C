--==============================================================
-- migrations/30_vol_line_locations.sql
-- O2C Platform — Multi-select Locations on Volume Rate Card Lines
--
-- Adds:
--   * OC_RC_VOL_LINE_LOCATION child table — one row per selected
--     country per volume line, FK -> oc_rc_vol_line (ON DELETE CASCADE)
--     and FK -> oc_country. UNIQUE(line_id, country_id).
--   * The oc.ratecard ORDS module must be re-applied afterwards so the
--     create / :id/update / :id/copy / GET :id handlers read & write the
--     new `locations` array (see step [2/2] note below).
--
-- Locations are picked from the existing oc_country master; the dropdown
-- is populated by the existing countries LOV (oc.lov / oc.masters).
--
-- Idempotent: -955 guard (table / index already exists). Safe to re-run.
-- Depends on: models/volume/01_tables.sql (oc_rc_vol_line), core/01 (oc_country)
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/2] OC_RC_VOL_LINE_LOCATION — multi-select locations per line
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

COMMIT;

PROMPT ============================================================
PROMPT [2/2] Re-apply ORDS module oc.ratecard
PROMPT ============================================================
PROMPT >> Run scripts/models/volume/02_ords.sql to rebuild the oc.ratecard
PROMPT >> module so create / :id/update / :id/copy / GET :id handle the
PROMPT >> per-line `locations` array. That script is a full DELETE_MODULE
PROMPT >> rebuild and is safe to re-run.
PROMPT >> e.g.  @../models/volume/02_ords.sql

PROMPT >> migrations/30_vol_line_locations.sql complete.
