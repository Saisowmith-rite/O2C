--==============================================================
-- accrual/07_accrual_ords.sql
-- O2C Platform — Revenue Accrual: ORDS module (oc.accrual)
--
-- Base path: /oc/accrual/   (full URL: <ords>/<schema>/oc/accrual/...)
-- Full rebuild (DELETE_MODULE first), consistent with oc.milestone.
--
-- Endpoints
--   GET    projects                                  list project headers
--   GET    projects/:id/resources                    resource lines for a project
--   POST   projects/:id/resources                    add resource allocation
--   PUT    resources/:id                             update resource allocation
--   DELETE resources/:id                             remove resource allocation
--   GET    calendar/:customerId/:countryId/:year/:month  client calendar
--   POST   calendar                                  upsert calendar entry
--   GET    timesheet/:projectId/:year/:month         timesheet headers
--   PUT    timesheet/header/:id                      update monthly header hours
--   GET    timesheet/lines/:headerId                 daily lines
--   PUT    timesheet/lines/:lineId                   update a daily line
--   GET    accruals                                  accrual list (V_OC_ACCRUAL_LIST)
--   GET    accruals/:id                              accrual header
--   GET    accruals/:id/lines                        accrual detail lines
--   POST   accruals                                  create accrual for project+month
--   PUT    accruals/:id                              save draft header
--   POST   accruals/:id/confirm                      confirm accrual
--   GET    accruals/:id/milestones                   milestone snapshot
--   GET    accruals/:id/btg                          balance-to-go
--   PUT    accruals/:id/btg                          upsert BTG + PM confirmation
--
-- NOTE: All write handlers emit their JSON response via HTP.P (not APEX_JSON).
--       APEX is not installed on every target schema (e.g. o2c_uat on SIT);
--       referencing APEX_JSON there makes ORDS reject the handler with a 403
--       ("...function or procedure...not accessible or does not exist"). HTP.P
--       is always available, matching migrations/20_ords_opportunities.sql.
--
-- Depends on: accrual/01-06.
--==============================================================
SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN ORDS.DELETE_MODULE(p_module_name => 'oc.accrual'); EXCEPTION WHEN OTHERS THEN NULL; END;
/

BEGIN
  ORDS.DEFINE_MODULE(
    p_module_name    => 'oc.accrual',
    p_base_path      => '/oc/accrual/',
    p_items_per_page => 0,
    p_status         => 'PUBLISHED',
    p_comments       => 'OC Revenue Accrual & Confirmation module.');
  COMMIT;
END;
/

-- ── GET projects ─────────────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT project_id, project_number, project_name, customer_id, customer_name,
             opportunity_id, opportunity_name, order_id, contract_id, revenue_model,
             currency_code,
             TO_CHAR(project_start_date,'YYYY-MM-DD') AS project_start_date,
             TO_CHAR(project_end_date,'YYYY-MM-DD')   AS project_end_date,
             rate_card_id, rate_card_number, status
        FROM v_oc_project_header
       WHERE status = 'Active'
       ORDER BY project_number
    ]');
  COMMIT;
END;
/

-- ── POST projects (create) ───────────────────────────────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_project
          (project_name, customer_id, opportunity_id, order_id, contract_id,
           rate_card_id, revenue_model, currency_code, project_start_date,
           project_end_date, status, created_by)
        VALUES
          (:projectName, :customerId, :opportunityId, :orderId, :contractId,
           :rateCardId, :revenueModel, :currencyCode,
           TO_DATE(:projectStartDate,'YYYY-MM-DD'), TO_DATE(:projectEndDate,'YYYY-MM-DD'),
           NVL(:status,'Active'), NVL(:createdBy,'SYSTEM'))
        RETURNING project_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"projectId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Project number already exists"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT/DELETE projects/:id ──────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_project SET
          project_name       = NVL(:projectName, project_name),
          customer_id        = NVL(:customerId, customer_id),
          opportunity_id     = NVL(:opportunityId, opportunity_id),
          order_id           = NVL(:orderId, order_id),
          contract_id        = NVL(:contractId, contract_id),
          rate_card_id       = NVL(:rateCardId, rate_card_id),
          revenue_model      = NVL(:revenueModel, revenue_model),
          currency_code      = NVL(:currencyCode, currency_code),
          project_start_date = NVL(TO_DATE(:projectStartDate,'YYYY-MM-DD'), project_start_date),
          project_end_date   = NVL(TO_DATE(:projectEndDate,'YYYY-MM-DD'), project_end_date),
          status             = NVL(:status, status),
          updated_by         = NVL(:updatedBy,'SYSTEM'),
          updated_on         = SYSTIMESTAMP
        WHERE project_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Project not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"projectId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        DELETE FROM oc_project WHERE project_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Project not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"projectId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 409;
        HTP.P('{"error":"Cannot delete: project is referenced by allocations, timesheets, accruals or revenue calcs"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET projects/:id/resources ───────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT allocation_id, resource_number, project_id, employee_name, employee_id,
             org_designation,
             TO_CHAR(allocation_start,'YYYY-MM-DD') AS allocation_start,
             TO_CHAR(allocation_end,'YYYY-MM-DD')   AS allocation_end,
             billing_status, resource_type, country_id, country_name,
             client_role_id, client_role_name, grade, skill,
             corp_cost_per_hr, bill_rate_per_hr, rate_currency,
             billable_hrs_per_day, allocation_pct, status
        FROM v_oc_resource_allocation
       WHERE project_id = :id
       ORDER BY resource_number
    ]');
  COMMIT;
END;
/

-- ── POST projects/:id/resources ──────────────────────────────
BEGIN
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'projects/:id/resources', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_resource_allocation
          (project_id, employee_name, employee_id, org_designation, corp_role_id, role_name,
           allocation_start, allocation_end, billing_status, resource_type, country_id,
           client_role_id, client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
           rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
        VALUES
          (:id, :employeeName, :employeeId, :orgDesignation, :corpRoleId, :roleName,
           TO_DATE(:allocationStart,'YYYY-MM-DD'), TO_DATE(:allocationEnd,'YYYY-MM-DD'),
           :billingStatus, :resourceType, :countryId, :clientRoleId, :clientRoleName,
           :grade, :skill, :corpCostPerHr, :billRatePerHr, :rateCurrency,
           NVL(:billableHrsPerDay,8), NVL(:allocationPct,100), 'Active', NVL(:createdBy,'SYSTEM'))
        RETURNING allocation_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"allocationId":' || v_id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT resources/:id ────────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'resources/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_resource_allocation SET
          employee_name    = NVL(:employeeName, employee_name),
          employee_id      = NVL(:employeeId, employee_id),
          org_designation  = NVL(:orgDesignation, org_designation),
          allocation_start = NVL(TO_DATE(:allocationStart,'YYYY-MM-DD'), allocation_start),
          allocation_end   = NVL(TO_DATE(:allocationEnd,'YYYY-MM-DD'), allocation_end),
          billing_status   = NVL(:billingStatus, billing_status),
          resource_type    = NVL(:resourceType, resource_type),
          country_id       = NVL(:countryId, country_id),
          client_role_id   = NVL(:clientRoleId, client_role_id),
          client_role_name = NVL(:clientRoleName, client_role_name),
          grade            = NVL(:grade, grade),
          skill            = NVL(:skill, skill),
          corp_cost_per_hr = NVL(:corpCostPerHr, corp_cost_per_hr),
          bill_rate_per_hr = NVL(:billRatePerHr, bill_rate_per_hr),
          rate_currency    = NVL(:rateCurrency, rate_currency),
          billable_hrs_per_day = NVL(:billableHrsPerDay, billable_hrs_per_day),
          allocation_pct   = NVL(:allocationPct, allocation_pct),
          status           = NVL(:status, status),
          updated_by       = NVL(:updatedBy,'SYSTEM')
        WHERE allocation_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Allocation not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"allocationId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  -- ── DELETE resources/:id ──
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources/:id', p_method => 'DELETE',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        DELETE FROM oc_resource_allocation WHERE allocation_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Allocation not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"allocationId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 409;
        HTP.P('{"error":"Cannot delete: resource is referenced by timesheets or accruals"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── POST resources (standalone create; projectId in body) ───
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'resources');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'resources', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        IF :projectId IS NULL THEN
          :status_code := 400;
          HTP.P('{"error":"projectId is required"}');
          RETURN;
        END IF;
        INSERT INTO oc_resource_allocation
          (project_id, employee_name, employee_id, org_designation, corp_role_id, role_name,
           allocation_start, allocation_end, billing_status, resource_type, country_id,
           client_role_id, client_role_name, grade, skill, corp_cost_per_hr, bill_rate_per_hr,
           rate_currency, billable_hrs_per_day, allocation_pct, status, created_by)
        VALUES
          (:projectId, :employeeName, :employeeId, :orgDesignation, :corpRoleId, :roleName,
           TO_DATE(:allocationStart,'YYYY-MM-DD'), TO_DATE(:allocationEnd,'YYYY-MM-DD'),
           :billingStatus, :resourceType, :countryId, :clientRoleId, :clientRoleName,
           :grade, :skill, :corpCostPerHr, :billRatePerHr, :rateCurrency,
           NVL(:billableHrsPerDay,8), NVL(:allocationPct,100), 'Active', NVL(:createdBy,'SYSTEM'))
        RETURNING allocation_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"allocationId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Resource already allocated to this project for that start date"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET calendar/:customerId/:countryId/:year/:month ─────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual',
    p_pattern => 'calendar/:customerId/:countryId/:year/:month');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual',
    p_pattern => 'calendar/:customerId/:countryId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT calendar_id, customer_id, opportunity_id, country_id,
             cal_month, cal_year, TO_CHAR(cal_date,'YYYY-MM-DD') AS cal_date,
             day_of_week, is_workday, description
        FROM oc_client_calendar
       WHERE customer_id = :customerId AND country_id = :countryId
         AND cal_year = :year AND cal_month = :month
       ORDER BY cal_date
    ]');
  COMMIT;
END;
/

-- ── POST calendar (upsert one date) ──────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'calendar');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'calendar', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_date DATE := TO_DATE(:calDate,'YYYY-MM-DD');
      BEGIN
        MERGE INTO oc_client_calendar t
        USING (SELECT :customerId AS cid, :countryId AS coid, v_date AS cdate FROM dual) s
        ON (t.customer_id = s.cid AND t.country_id = s.coid AND t.cal_date = s.cdate)
        WHEN MATCHED THEN UPDATE SET
          is_workday = NVL(:isWorkday, t.is_workday),
          description = :description,
          opportunity_id = :opportunityId,
          updated_by = NVL(:updatedBy,'SYSTEM')
        WHEN NOT MATCHED THEN INSERT
          (customer_id, opportunity_id, country_id, cal_month, cal_year, cal_date,
           is_workday, description, created_by)
        VALUES
          (:customerId, :opportunityId, :countryId,
           EXTRACT(MONTH FROM v_date), EXTRACT(YEAR FROM v_date), v_date,
           NVL(:isWorkday,'Y'), :description, NVL(:createdBy,'SYSTEM'));
        COMMIT; :status_code := 200;
        HTP.P('{"status":"ok"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── POST calendar/bulk (upsert many dates in one round-trip) ─
-- dates arrive as a comma-separated ISO list (datesCsv); split in-SQL and
-- upsert every day with a single MERGE.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'calendar/bulk');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'calendar/bulk', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_cnt PLS_INTEGER := 0;
      BEGIN
        MERGE INTO oc_client_calendar t
        USING (
          SELECT :customerId AS cid,
                 :countryId  AS coid,
                 TO_DATE(TRIM(REGEXP_SUBSTR(:datesCsv, '[^,]+', 1, LEVEL)), 'YYYY-MM-DD') AS cdate
            FROM dual
          CONNECT BY LEVEL <= REGEXP_COUNT(:datesCsv, '[^,]+')
        ) s
        ON (t.customer_id = s.cid AND t.country_id = s.coid AND t.cal_date = s.cdate)
        WHEN MATCHED THEN UPDATE SET
          is_workday     = NVL(:isWorkday, t.is_workday),
          description    = :description,
          opportunity_id = :opportunityId,
          updated_by     = NVL(:updatedBy, NVL(:createdBy, 'SYSTEM'))
        WHEN NOT MATCHED THEN INSERT
          (customer_id, opportunity_id, country_id, cal_month, cal_year, cal_date,
           is_workday, description, created_by)
        VALUES
          (:customerId, :opportunityId, :countryId,
           EXTRACT(MONTH FROM s.cdate), EXTRACT(YEAR FROM s.cdate), s.cdate,
           NVL(:isWorkday, 'Y'), :description, NVL(:createdBy, 'SYSTEM'));
        v_cnt := SQL%ROWCOUNT;
        COMMIT; :status_code := 200;
        HTP.P('{"status":"ok","count":' || v_cnt || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET timesheet/:projectId/:year/:month ────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/:projectId/:year/:month', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_header_id, project_id, allocation_id, employee_id, employee_name,
             billing_status, period_year, period_month, working_days, cap_type, cap_hours,
             leave_hours, billable_hours, non_billable_hours, total_hours, client_role,
             bill_rate_per_hr, revenue, status
        FROM oc_timesheet_header
       WHERE project_id = :projectId AND period_year = :year AND period_month = :month
       ORDER BY employee_name
    ]');
  COMMIT;
END;
/

-- ── PUT timesheet/header/:id ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/header/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/header/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_timesheet_header SET
          working_days       = NVL(:workingDays, working_days),
          cap_type           = NVL(:capType, cap_type),
          cap_hours          = NVL(:capHours, cap_hours),
          leave_hours        = NVL(:leaveHours, leave_hours),
          billable_hours     = NVL(:billableHours, billable_hours),
          non_billable_hours = NVL(:nonBillableHours, non_billable_hours),
          bill_rate_per_hr   = NVL(:billRatePerHr, bill_rate_per_hr),
          status             = NVL(:status, status),
          updated_by         = NVL(:updatedBy,'SYSTEM')
        WHERE ts_header_id = :id;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Timesheet header not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"tsHeaderId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── POST timesheet (create monthly header) ──────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_timesheet_header
          (project_id, allocation_id, employee_id, employee_name, billing_status,
           period_year, period_month, working_days, cap_type, cap_hours, leave_hours,
           billable_hours, non_billable_hours, client_role, bill_rate_per_hr, status, created_by)
        VALUES
          (:projectId, :allocationId, :employeeId, :employeeName, :billingStatus,
           :periodYear, :periodMonth, :workingDays, :capType, :capHours, NVL(:leaveHours,0),
           NVL(:billableHours,0), NVL(:nonBillableHours,0), :clientRole, :billRatePerHr,
           'Draft', NVL(:createdBy,'SYSTEM'))
        RETURNING ts_header_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"tsHeaderId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Timesheet already exists for this resource and period"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET / POST timesheet/lines/:headerId ─────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT ts_line_id, ts_header_id, TO_CHAR(entry_date,'YYYY-MM-DD') AS entry_date,
             billable_hours, non_billable_hours, is_leave, remarks
        FROM oc_timesheet_line
       WHERE ts_header_id = :headerId
       ORDER BY entry_date
    ]');
  -- Create a daily line under a header (rollup trigger updates header totals).
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:headerId', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_id NUMBER;
      BEGIN
        INSERT INTO oc_timesheet_line
          (ts_header_id, entry_date, billable_hours, non_billable_hours, is_leave, remarks, created_by)
        VALUES
          (:headerId, TO_DATE(:entryDate,'YYYY-MM-DD'), NVL(:billableHours,0),
           NVL(:nonBillableHours,0), NVL(:isLeave,'N'), :remarks, NVL(:createdBy,'SYSTEM'))
        RETURNING ts_line_id INTO v_id;
        COMMIT;
        :status_code := 201;
        HTP.P('{"tsLineId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"A line for this date already exists"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── PUT timesheet/lines/:lineId/update ───────────────────────
-- NOTE: distinct pattern from GET 'timesheet/lines/:headerId'. Two templates
-- with the same URI shape (timesheet/lines/{x}) collide and make ORDS fail to
-- route the whole module, so the single-line update uses a '/update' suffix.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:lineId/update');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'timesheet/lines/:lineId/update', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_timesheet_line SET
          billable_hours     = NVL(:billableHours, billable_hours),
          non_billable_hours = NVL(:nonBillableHours, non_billable_hours),
          is_leave           = NVL(:isLeave, is_leave),
          remarks            = :remarks,
          updated_by         = NVL(:updatedBy,'SYSTEM')
        WHERE ts_line_id = :lineId;
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 404;
          HTP.P('{"error":"Timesheet line not found"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"tsLineId":' || :lineId || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals (list) ──────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT accrual_id, project_number, project_name, customer_name, opportunity_name,
             revenue_model, contract_number, currency_code, status, period_label,
             period_year, period_month, total_calc_revenue, total_milestone_revenue
        FROM v_oc_accrual_list
       ORDER BY period_year DESC, period_month DESC, project_number
    ]');
  -- ── POST accruals (create header for project+month) ──
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE
        v_id NUMBER; v_yr NUMBER := :periodYear; v_mo NUMBER := :periodMonth;
        v_label VARCHAR2(10);
        v_h v_oc_project_header%ROWTYPE;
      BEGIN
        SELECT * INTO v_h FROM v_oc_project_header WHERE project_id = :projectId;
        v_label := INITCAP(TO_CHAR(TO_DATE(v_mo,'MM'),'Mon')) || '-' || v_yr;
        INSERT INTO oc_accrual_header
          (project_id, rate_card_id, customer_name, contract_number, period_year, period_month,
           period_label, revenue_model, currency_code, status, created_by)
        VALUES
          (:projectId, v_h.rate_card_id, v_h.customer_name, v_h.contract_id, v_yr, v_mo,
           v_label, v_h.revenue_model, v_h.currency_code, 'Draft', NVL(:createdBy,'SYSTEM'))
        RETURNING accrual_id INTO v_id;
        COMMIT; :status_code := 201;
        HTP.P('{"accrualId":' || v_id || '}');
      EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual already exists for this project and month"}');
        WHEN OTHERS THEN
          ROLLBACK; :status_code := 400;
          HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET/PUT accruals/:id ─────────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT a.accrual_id, a.project_id, p.project_number, p.project_name,
             a.customer_name, o.opportunity_name, a.contract_number, a.period_year,
             a.period_month, a.period_label, a.revenue_model, a.currency_code,
             a.revenue_source, a.total_calc_revenue, a.total_milestone_revenue,
             a.total_resources, a.status, a.confirmed_by,
             TO_CHAR(a.confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_header a
        JOIN oc_project p ON p.project_id = a.project_id
        LEFT JOIN oc_opportunities_master o ON o.opportunity_id = p.opportunity_id
       WHERE a.accrual_id = :id
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        UPDATE oc_accrual_header SET
          revenue_source          = NVL(:revenueSource, revenue_source),
          total_calc_revenue      = NVL(:totalCalcRevenue, total_calc_revenue),
          total_milestone_revenue = NVL(:totalMilestoneRevenue, total_milestone_revenue),
          total_resources         = NVL(:totalResources, total_resources),
          updated_by              = NVL(:updatedBy,'SYSTEM')
        WHERE accrual_id = :id AND status = 'Draft';
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals/:id/lines ───────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/lines');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/lines', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT accrual_line_id, accrual_id, allocation_id, employee_id, employee_name,
             billing_status, cap_type, cap_hours, total_ts_hours, billable_hours,
             non_billable_hours, client_role, country, bill_rate_per_hr,
             calculated_revenue, volume_tier, effective_rate, volume_revenue, pq_revenue
        FROM v_oc_accrual_detail
       WHERE accrual_id = :id
       ORDER BY employee_name
    ]');
  COMMIT;
END;
/

-- ── POST accruals/:id/confirm ────────────────────────────────
-- Recomputes T&M-style line revenue (billable x rate) and rolls up to
-- the header, then locks the accrual. Volume / Milestone / Capacity
-- specific overrides are applied in oc_accrual_line before confirm.
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/confirm', p_method => 'POST',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      DECLARE v_total NUMBER(18,2);
      BEGIN
        -- Default calculated_revenue for lines that don't already carry a
        -- model-specific override (volume_revenue / pq_revenue).
        UPDATE oc_accrual_line
           SET calculated_revenue =
                 COALESCE(volume_revenue, pq_revenue,
                          NVL(billable_hours,0) * NVL(bill_rate_per_hr,0))
         WHERE accrual_id = :id;
        SELECT NVL(SUM(calculated_revenue),0) INTO v_total
          FROM oc_accrual_line WHERE accrual_id = :id;
        UPDATE oc_accrual_header
           SET total_calc_revenue = v_total,
               status       = 'Confirmed',
               confirmed_by = NVL(:confirmedBy,'SYSTEM'),
               confirmed_on = SYSTIMESTAMP,
               updated_by   = NVL(:confirmedBy,'SYSTEM')
         WHERE accrual_id = :id AND status = 'Draft';
        IF SQL%ROWCOUNT = 0 THEN
          ROLLBACK; :status_code := 409;
          HTP.P('{"error":"Accrual not found or already confirmed"}');
          RETURN;
        END IF;
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || ',"totalCalcRevenue":' || v_total || ',"status":"Confirmed"}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── GET accruals/:id/milestones ──────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/milestones', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT snap_id, accrual_id, milestone_id, milestone_name,
             TO_CHAR(due_date,'YYYY-MM-DD') AS due_date, amount, is_billed
        FROM oc_accrual_milestone_snap
       WHERE accrual_id = :id
       ORDER BY due_date
    ]');
  COMMIT;
END;
/

-- ── GET/PUT accruals/:id/btg ─────────────────────────────────
BEGIN
  ORDS.DEFINE_TEMPLATE(p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg', p_method => 'GET',
    p_source_type => ORDS.source_type_collection_feed,
    p_source => q'[
      SELECT btg_id, accrual_id, total_effort_hrs, effort_to_go_hrs, pm_confirmation_note,
             confirmed_by, TO_CHAR(confirmed_on,'YYYY-MM-DD"T"HH24:MI:SS') AS confirmed_on
        FROM oc_accrual_btg
       WHERE accrual_id = :id
    ]');
  ORDS.DEFINE_HANDLER(
    p_module_name => 'oc.accrual', p_pattern => 'accruals/:id/btg', p_method => 'PUT',
    p_source_type => ORDS.source_type_plsql,
    p_source => q'[
      BEGIN
        MERGE INTO oc_accrual_btg t
        USING (SELECT :id AS aid FROM dual) s ON (t.accrual_id = s.aid)
        WHEN MATCHED THEN UPDATE SET
          total_effort_hrs     = NVL(:totalEffortHrs, t.total_effort_hrs),
          effort_to_go_hrs     = NVL(:effortToGoHrs, t.effort_to_go_hrs),
          pm_confirmation_note = :pmConfirmationNote,
          confirmed_by         = :confirmedBy,
          confirmed_on         = CASE WHEN :confirmedBy IS NULL THEN t.confirmed_on ELSE SYSTIMESTAMP END,
          updated_by           = NVL(:confirmedBy,'SYSTEM')
        WHEN NOT MATCHED THEN INSERT
          (accrual_id, total_effort_hrs, effort_to_go_hrs, pm_confirmation_note,
           confirmed_by, confirmed_on, created_by)
        VALUES
          (:id, NVL(:totalEffortHrs,0), NVL(:effortToGoHrs,0), :pmConfirmationNote,
           :confirmedBy, CASE WHEN :confirmedBy IS NULL THEN NULL ELSE SYSTIMESTAMP END,
           NVL(:confirmedBy,'SYSTEM'));
        COMMIT; :status_code := 200;
        HTP.P('{"accrualId":' || :id || '}');
      EXCEPTION WHEN OTHERS THEN
        ROLLBACK; :status_code := 400;
        HTP.P('{"error":"' || REPLACE(SQLERRM,'"','\"') || '"}');
      END;
    ]');
  COMMIT;
END;
/

-- ── ORDS-enable the accrual read views for VBCS auto-REST ────
DECLARE
  PROCEDURE enable_obj(p_object VARCHAR2, p_alias VARCHAR2, p_type VARCHAR2 DEFAULT 'VIEW') IS
  BEGIN
    ORDS.ENABLE_OBJECT(
      p_enabled => TRUE, p_schema => SYS_CONTEXT('USERENV','CURRENT_USER'),
      p_object => p_object, p_object_type => p_type, p_object_alias => p_alias,
      p_auto_rest_auth => FALSE);
  END;
BEGIN
  enable_obj('V_OC_PROJECT_HEADER',     'v_oc_project_header');
  enable_obj('V_OC_RESOURCE_ALLOCATION','v_oc_resource_allocation');
  enable_obj('V_OC_ACCRUAL_LIST',       'v_oc_accrual_list');
  enable_obj('V_OC_ACCRUAL_DETAIL',     'v_oc_accrual_detail');
  COMMIT;
END;
/

PROMPT
PROMPT ============================================================
PROMPT accrual/07_accrual_ords complete.  Module: oc.accrual
PROMPT ============================================================
