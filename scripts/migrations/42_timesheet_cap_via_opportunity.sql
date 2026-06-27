--==============================================================
-- migrations/42_timesheet_cap_via_opportunity.sql
-- O2C Platform — Resolve the timesheet cap through opportunity + client
--
-- Supersedes the rate-card lookup in migrations/39 and 41.
--
-- The rate card is NOT linked from oc_project.rate_card_id (null in practice).
-- A project is linked to a CLIENT (oc_project.customer_id) and an OPPORTUNITY
-- (oc_project.opportunity_id); the rate card carries the same pair
-- (oc_rate_card.client_id + opportunity_id). So the correct chain is:
--
--   timesheet -> allocation -> project (customer_id, opportunity_id)
--             -> oc_rate_card  [best version for that client+opportunity]
--             -> oc_rc_info.capped_hours_onsite/_offshore
--             -> picked by the resource's location (country -> location map)
--
-- "Best version" = Approved first, then highest version_no.
--
-- Rebuilds: trg_oc_tsh_location (insert-time store) + the timesheet GET
-- (live display) + a non-destructive backfill. Auto-detects the caps table
-- (OC_RC_INFO here; OC_RC_ADDITIONAL_INFO only holds legacy INFO_JSON).
-- Idempotent. Depends on: migrations/38, accrual/02, core (oc_project,
-- oc_rate_card), models/tm/05 (oc_rc_info).
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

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
  DBMS_OUTPUT.PUT_LINE('Caps sourced from: ' || v_tbl);

  ----------------------------------------------------------------
  -- [1/3] Insert-time trigger: derive location + store the cap.
  ----------------------------------------------------------------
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
          LEFT JOIN oc_project p ON p.project_id = ra.project_id
          LEFT JOIN (
            SELECT client_id, opportunity_id, rate_card_id,
                   ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_id
                     ORDER BY CASE WHEN status='Approved' THEN 0 ELSE 1 END, version_no DESC) rn
              FROM oc_rate_card
          ) rc ON rc.client_id = p.customer_id
              AND rc.opportunity_id = p.opportunity_id
              AND rc.rn = 1
          LEFT JOIN }' || v_tbl || q'{ ci ON ci.rate_card_id = rc.rate_card_id
         WHERE ra.allocation_id = :NEW.allocation_id;
      EXCEPTION WHEN NO_DATA_FOUND THEN
        v_loc := 'Onsite'; v_on := NULL; v_off := NULL;
      END;

      IF :NEW.location_type IS NULL THEN
        :NEW.location_type := v_loc;
      END IF;

      IF :NEW.cap_hours IS NULL THEN
        :NEW.cap_hours := CASE :NEW.location_type WHEN 'Offshore' THEN v_off ELSE v_on END;
        IF :NEW.cap_hours IS NOT NULL AND :NEW.cap_type IS NULL THEN
          :NEW.cap_type := :NEW.location_type;
        END IF;
      END IF;
    END;
  }';
  DBMS_OUTPUT.PUT_LINE('[1/3] trg_oc_tsh_location rebuilt.');

  ----------------------------------------------------------------
  -- [2/3] GET timesheet: resolve the cap LIVE for display.
  ----------------------------------------------------------------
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
        LEFT JOIN (
          SELECT client_id, opportunity_id, rate_card_id,
                 ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_id
                   ORDER BY CASE WHEN status='Approved' THEN 0 ELSE 1 END, version_no DESC) rn
            FROM oc_rate_card
        ) rc ON rc.client_id = p.customer_id
            AND rc.opportunity_id = p.opportunity_id
            AND rc.rn = 1
        LEFT JOIN }' || v_tbl || q'{ ci ON ci.rate_card_id = rc.rate_card_id
       WHERE h.project_id = :projectId AND h.period_year = :year AND h.period_month = :month
       ORDER BY h.employee_name
    }';

  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual',
    p_pattern     => 'timesheet/:projectId/:year/:month',
    p_method      => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source      => l_src);
  DBMS_OUTPUT.PUT_LINE('[2/3] GET timesheet re-defined (live cap via opportunity).');

  ----------------------------------------------------------------
  -- [3/3] Backfill stored cap_hours on existing headers (NULL only).
  ----------------------------------------------------------------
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
        LEFT JOIN oc_country_location_map m ON m.country_id = ra.country_id AND m.status = 'Active'
        LEFT JOIN oc_project p ON p.project_id = h.project_id
        LEFT JOIN (
          SELECT client_id, opportunity_id, rate_card_id,
                 ROW_NUMBER() OVER (PARTITION BY client_id, opportunity_id
                   ORDER BY CASE WHEN status='Approved' THEN 0 ELSE 1 END, version_no DESC) rn
            FROM oc_rate_card
        ) rc ON rc.client_id = p.customer_id
            AND rc.opportunity_id = p.opportunity_id
            AND rc.rn = 1
        LEFT JOIN }' || v_tbl || q'{ ci ON ci.rate_card_id = rc.rate_card_id
       WHERE h.cap_hours IS NULL
    ) s
    ON (h.ts_header_id = s.ts_header_id)
    WHEN MATCHED THEN
      UPDATE SET h.cap_hours = s.eff_cap,
                 h.cap_type  = NVL(h.cap_type, CASE WHEN s.eff_cap IS NOT NULL THEN s.eff_loc END),
                 h.location_type = NVL(h.location_type, s.eff_loc)
      WHERE s.eff_cap IS NOT NULL
  }';
  DBMS_OUTPUT.PUT_LINE('[3/3] Backfill complete: ' || SQL%ROWCOUNT || ' header(s) updated.');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT migrations/42_timesheet_cap_via_opportunity complete.
PROMPT ============================================================
</content>
