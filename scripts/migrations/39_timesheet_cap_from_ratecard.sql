--==============================================================
-- migrations/39_timesheet_cap_from_ratecard.sql
-- O2C Platform — Auto-apply the rate card's onsite/offshore cap to timesheets
--
-- Closes the loop:
--   resource.country_id
--     -> oc_country_location_map.location_type        (migrations/38)
--     -> <rate-card additional-info>.capped_hours_onsite/_offshore
--     -> oc_timesheet_header.cap_hours / cap_type
--
-- The structured capped-hours columns live on the rate-card Additional Info
-- table. Its name DIVERGES across environments:
--   * Restructured / fresh-install schema -> OC_RC_INFO
--   * This deployment                      -> OC_RC_ADDITIONAL_INFO
-- so this migration auto-detects whichever table actually has
-- CAPPED_HOURS_ONSITE and builds the trigger + backfill against it.
--
-- Replaces trg_oc_tsh_location (from migrations/38): on INSERT it now derives
-- location_type from the allocation's country AND pulls the matching cap from
-- the rate card. Both set only when not supplied (explicit payload wins).
--
-- Idempotent (CREATE OR REPLACE). Backfill is non-destructive (NULL cap only).
-- Depends on: migrations/38, accrual/02 (oc_resource_allocation),
--             core (oc_project), rate-card additional-info table.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] Detect caps table, rebuild trg_oc_tsh_location, backfill
PROMPT ============================================================

DECLARE
  v_tbl VARCHAR2(30);
BEGIN
  -- Which table holds the structured onsite/offshore caps in THIS schema?
  SELECT MAX(table_name) INTO v_tbl
    FROM user_tab_columns
   WHERE column_name = 'CAPPED_HOURS_ONSITE'
     AND table_name IN ('OC_RC_ADDITIONAL_INFO','OC_RC_INFO');

  IF v_tbl IS NULL THEN
    RAISE_APPLICATION_ERROR(-20001,
      'No table with CAPPED_HOURS_ONSITE found (looked at OC_RC_ADDITIONAL_INFO, OC_RC_INFO).');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Rate-card caps sourced from: ' || v_tbl);

  -- Rebuild the trigger against the detected table.
  EXECUTE IMMEDIATE q'{
    CREATE OR REPLACE TRIGGER trg_oc_tsh_location
    BEFORE INSERT ON oc_timesheet_header
    FOR EACH ROW
    DECLARE
      v_loc VARCHAR2(20); v_on NUMBER; v_off NUMBER;
    BEGIN
      BEGIN
        SELECT NVL(m.location_type,'Onsite'), ci.capped_hours_onsite, ci.capped_hours_offshore
          INTO v_loc, v_on, v_off
          FROM oc_resource_allocation ra
          LEFT JOIN oc_country_location_map m
            ON m.country_id = ra.country_id AND m.status = 'Active'
          LEFT JOIN oc_project p  ON p.project_id  = ra.project_id
          LEFT JOIN }' || v_tbl || q'{ ci ON ci.rate_card_id = p.rate_card_id
         WHERE ra.allocation_id = :NEW.allocation_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        v_loc := 'Onsite'; v_on := NULL; v_off := NULL;
      END;

      IF :NEW.location_type IS NULL THEN
        :NEW.location_type := v_loc;
      END IF;

      IF :NEW.cap_hours IS NULL THEN
        :NEW.cap_hours := CASE :NEW.location_type
                            WHEN 'Offshore' THEN v_off
                            ELSE v_on
                          END;
        IF :NEW.cap_hours IS NOT NULL AND :NEW.cap_type IS NULL THEN
          :NEW.cap_type := :NEW.location_type;
        END IF;
      END IF;
    END;
  }';
  DBMS_OUTPUT.PUT_LINE('trg_oc_tsh_location replaced.');

  -- Non-destructive backfill: fill cap_hours only where it is currently NULL.
  EXECUTE IMMEDIATE q'{
    MERGE INTO oc_timesheet_header h
    USING (
      SELECT h.ts_header_id,
             CASE NVL(h.location_type, NVL(m.location_type,'Onsite'))
               WHEN 'Offshore' THEN ci.capped_hours_offshore
               ELSE ci.capped_hours_onsite
             END AS eff_cap,
             NVL(h.location_type, NVL(m.location_type,'Onsite')) AS eff_loc
        FROM oc_timesheet_header h
        JOIN oc_resource_allocation ra ON ra.allocation_id = h.allocation_id
        LEFT JOIN oc_country_location_map m
          ON m.country_id = ra.country_id AND m.status = 'Active'
        LEFT JOIN oc_project p  ON p.project_id  = ra.project_id
        LEFT JOIN }' || v_tbl || q'{ ci ON ci.rate_card_id = p.rate_card_id
       WHERE h.cap_hours IS NULL
    ) s
    ON (h.ts_header_id = s.ts_header_id)
    WHEN MATCHED THEN
      UPDATE SET h.cap_hours = s.eff_cap,
                 h.cap_type  = NVL(h.cap_type, CASE WHEN s.eff_cap IS NOT NULL THEN s.eff_loc END),
                 h.location_type = NVL(h.location_type, s.eff_loc)
      WHERE s.eff_cap IS NOT NULL
  }';
  DBMS_OUTPUT.PUT_LINE('Backfill complete: ' || SQL%ROWCOUNT || ' header(s) updated.');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/39_timesheet_cap_from_ratecard complete.
PROMPT ============================================================
</content>
