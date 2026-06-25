--==============================================================
-- core/patch_location_line.sql
-- O2C Platform — Multi-Location support on Volume rate-card lines
--
-- Adds a LOCATION column to oc_rc_vol_line so a Volume rate-card
-- line can carry one or more country names (stored as a
-- comma-joined string, e.g. "Australia,India"). The value is
-- written/read by the oc.ratecard ORDS module
-- (models/volume/02_ords.sql). The Location field is only exposed
-- in the UI for the Volume revenue model, so only the Volume line
-- table needs the column.
--
-- Idempotent: safe to run repeatedly. Run this on an EXISTING /
-- live DB that you are NOT wiping. (A full reinstall via
-- install_all.sql already creates the column from the base DDL in
-- models/volume/01_tables.sql.)
--
-- Run order: BEFORE re-running models/volume/02_ords.sql (the ORDS
-- handlers reference the LOCATION column, so it must exist first).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT  Add LOCATION column to oc_rc_vol_line
PROMPT ============================================================

BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rc_vol_line ADD LOCATION VARCHAR2(1000 CHAR)';
  DBMS_OUTPUT.PUT_LINE('Added LOCATION column to oc_rc_vol_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN                         -- ORA-01430: column already exists
    DBMS_OUTPUT.PUT_LINE('LOCATION already exists on oc_rc_vol_line — skipped.');
  ELSE
    RAISE;
  END IF;
END;
/

COMMIT;

PROMPT >> core/patch_location_line.sql complete.
PROMPT >> Added: LOCATION column to oc_rc_vol_line
