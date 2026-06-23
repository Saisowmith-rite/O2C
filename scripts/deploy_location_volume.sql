--==============================================================
-- scripts/deploy_location_volume.sql
-- ONE-SHOT DEPLOY: Volume rate-card line "Location" (multi-country)
--
-- Run this single file against your EXISTING database to enable
-- the Location field end-to-end on the Volume model. It:
--   1) adds the LOCATION column to oc_rc_vol_line (idempotent), then
--   2) rebuilds the oc.ratecard ORDS module so create/update/copy
--      write Location and GET returns it.
--
-- HOW TO RUN (from the repo root, as your oc_* schema owner):
--   SQLcl / SQL*Plus :  @scripts/deploy_location_volume.sql
--   SQL Developer    :  open this file, run as Script (F5)
--
-- Safe to re-run. Do NOT run install_all.sql (it drops everything).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT  [1/2] Add LOCATION column to oc_rc_vol_line
PROMPT ============================================================
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE oc_rc_vol_line ADD LOCATION VARCHAR2(1000 CHAR)';
  DBMS_OUTPUT.PUT_LINE('Added LOCATION column to oc_rc_vol_line.');
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE = -1430 THEN                         -- ORA-01430: column already exists
    DBMS_OUTPUT.PUT_LINE('LOCATION already exists on oc_rc_vol_line - skipped.');
  ELSE
    RAISE;
  END IF;
END;
/
COMMIT;

PROMPT ============================================================
PROMPT  [2/2] Rebuild oc.ratecard ORDS module (with Location)
PROMPT ============================================================
-- Pulls in the full module definition from models/volume/02_ords.sql.
-- (@@ resolves relative to THIS file's folder, i.e. scripts/.)
@@models/volume/02_ords.sql

PROMPT >> deploy_location_volume.sql complete.
PROMPT >> Now republish the VBCS app for the frontend save/load.
