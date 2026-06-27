--==============================================================
-- migrations/41_timesheet_get_live_cap.sql
-- O2C Platform — Show the rate card's onsite/offshore cap on the timesheet grid
--
-- Problem: the timesheet grid's "Cap Hrs" column binds to cap_hours from
-- GET /oc/accrual/timesheet/:projectId/:year/:month, but that returns only the
-- STORED oc_timesheet_header.cap_hours. Rows imported before the derivation
-- trigger (migrations/39) — or refreshed via UPDATE on re-sync — have a NULL
-- cap, so the column shows blank even though the rate card defines caps.
--
-- Fix: re-define that GET to resolve the cap LIVE:
--   stored cap_hours  ELSE  rate-card cap for the resource's location
--   (resource.country_id -> oc_country_location_map -> capped_hours_*).
-- A manually-set cap_hours still wins (NVL). location_type is also resolved
-- live so display never depends on the stored column.
--
-- Auto-detects the additional-info table (OC_RC_ADDITIONAL_INFO vs OC_RC_INFO),
-- same divergence handled in migrations/39. Idempotent (re-defines the handler).
-- Depends on: migrations/38, 39; oc.accrual ORDS module.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

PROMPT ============================================================
PROMPT [1/1] Re-define GET timesheet/:projectId/:year/:month — live cap
PROMPT ============================================================

DECLARE
  v_tbl VARCHAR2(30);
  l_src CLOB;
BEGIN
  SELECT MAX(table_name) INTO v_tbl
    FROM user_tab_columns
   WHERE column_name = 'CAPPED_HOURS_ONSITE'
     AND table_name IN ('OC_RC_ADDITIONAL_INFO','OC_RC_INFO');

  IF v_tbl IS NULL THEN
    RAISE_APPLICATION_ERROR(-20001,
      'No table with CAPPED_HOURS_ONSITE found (OC_RC_ADDITIONAL_INFO / OC_RC_INFO).');
  END IF;
  DBMS_OUTPUT.PUT_LINE('Timesheet cap resolved live from: ' || v_tbl);

  l_src :=
    q'{
      SELECT h.ts_header_id, h.project_id, h.allocation_id, h.employee_id, h.employee_name,
             h.billing_status, h.period_year, h.period_month, h.working_days, h.cap_type,
             NVL(h.cap_hours,
                 CASE NVL(h.location_type, NVL(m.location_type,'Onsite'))
                   WHEN 'Offshore' THEN ci.capped_hours_offshore
                   ELSE ci.capped_hours_onsite
                 END) AS cap_hours,
             h.leave_hours, h.billable_hours, h.non_billable_hours, h.total_hours, h.client_role,
             h.bill_rate_per_hr, h.revenue, h.status,
             NVL(h.location_type, NVL(m.location_type,'Onsite')) AS location_type,
             TO_CHAR(NVL(h.updated_on, h.created_on), 'YYYY-MM-DD"T"HH24:MI:SS') AS last_synced_on
        FROM oc_timesheet_header h
        LEFT JOIN oc_resource_allocation ra ON ra.allocation_id = h.allocation_id
        LEFT JOIN oc_country_location_map m  ON m.country_id = ra.country_id AND m.status = 'Active'
        LEFT JOIN oc_project p               ON p.project_id = h.project_id
        LEFT JOIN }' || v_tbl || q'{ ci      ON ci.rate_card_id = p.rate_card_id
       WHERE h.project_id = :projectId AND h.period_year = :year AND h.period_month = :month
       ORDER BY h.employee_name
    }';

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual',
    p_pattern     => 'timesheet/:projectId/:year/:month',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => l_src);
  COMMIT;
  DBMS_OUTPUT.PUT_LINE('GET timesheet/:projectId/:year/:month re-defined (live cap).');
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/41_timesheet_get_live_cap complete.
PROMPT ============================================================
</content>
