/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function num(v) { var n = parseFloat(v); return isNaN(n) ? 0 : n; }

  /**
   * "Get Timesheet" — pulls the project's timesheet detail from RitePulse and
   * upserts one OC_TIMESHEET_HEADER per employee for the selected month.
   * Daily lines are pulled per-employee on View (tsViewChain).
   *
   *   RitePulse: GET /api/revenue/multiple?filter=timesheet_date_filter
   *                   &project_code=<code>&date=<1st of month>
   *   Header:    POST /oc/accrual/timesheet/import   (one per employee)
   *
   * project_code = selected project's code (ts_projId). CORS caveat applies —
   * see docs/ritepulse_resource_sync_mapping.md for the server-side fallback.
   */
  class getTimesheetChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';
      var RP_BASE   = 'https://ritepulse-dev.rite.digital/api/revenue/multiple';
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'RITEPULSE';

      var projPk   = $page.variables.ts_projPk;
      var projCode = $page.variables.ts_projId;
      if (!$page.variables.selectedProjectName || !projPk || !projCode) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Project required',
          message: 'Please select a Project Name before getting the timesheet.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var yr = $page.variables.tsYear;
      var mo = $page.variables.tsMonth;
      // Entire project to date: from project start up to TODAY (not project end,
      // which may be in the future and have no data yet).
      var _t = new Date();
      var fromDate = String($page.variables.ts_start || '').substring(0, 10);
      var toDate   = _t.getFullYear() + '-' + pad(_t.getMonth() + 1) + '-' + pad(_t.getDate());

      try {
        var url = RP_BASE + '?filter=timesheet_date_filter&project_code=' + encodeURIComponent(projCode) +
                  '&from_date=' + encodeURIComponent(fromDate) + '&to_date=' + encodeURIComponent(toDate);
        var resp = await fetch(url, { method: 'GET', headers: { 'Accept': 'application/json' } });
        if (resp.status === 404) {
          // Project isn't in RitePulse — clear the grid so stale rows from a
          // previously-viewed project don't linger.
          $page.variables.tsRows = [];
          $page.variables.tsRowsADP.data = [];
          $page.variables.tsTotalDisplay = '';
          $page.variables.tsLastSynced = '';
          await Actions.fireNotificationEvent(context, {
            summary: 'Project not found',
            message: 'Project details not found in your Project Management System.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }
        if (!resp.ok) throw new Error('RitePulse HTTP ' + resp.status);
        var rows = await resp.json();
        if (!Array.isArray(rows) || rows.length === 0) {
          await Actions.fireNotificationEvent(context, {
            summary: 'No timesheet', message: 'RitePulse returned no timesheet for this project.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }

        // Aggregate the task-day rows (for the selected month) into one header per employee.
        var emp = {};
        rows.forEach(function (r) {
          var id = r.employee_id;
          if (!id) return;
          if (!emp[id]) {
            emp[id] = { employeeId: id, employeeName: r.employee_name,
                        billRate: num(r.bill_rate_per_hr),
                        // Header-level billing status = the resource's own billable
                        // status, NOT the per-task line status.
                        billing: r.resource_billable_status || r.billing_status,
                        bill: 0, nonbill: 0, leave: 0 };
          }
          emp[id].bill    += num(r.billable_hours);
          emp[id].nonbill += num(r.non_billable_hours);
          emp[id].leave   += num(r.leave);
          if (r.bill_rate_per_hr) emp[id].billRate = num(r.bill_rate_per_hr);
          if (r.employee_name)    emp[id].employeeName = r.employee_name;
          if (r.resource_billable_status) emp[id].billing = r.resource_billable_status;
        });

        var ids = Object.keys(emp), ok = 0, fail = 0;
        for (var i = 0; i < ids.length; i++) {
          var e = emp[ids[i]];
          var body = {
            projectId: projPk, employeeId: e.employeeId, employeeName: e.employeeName,
            billingStatus: e.billing || 'billable', periodYear: yr, periodMonth: mo,
            billRatePerHr: e.billRate, billableHours: e.bill, nonBillableHours: e.nonbill,
            leaveHours: e.leave, createdBy: actor
          };
          try {
            var ir = await fetch(ORDS_BASE + '/oc/accrual/timesheet/import', {
              method: 'POST', headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify(body)
            });
            if (ir.ok) { ok++; } else { fail++; }
          } catch (x) { fail++; }
        }

        // Stamp the last-sync time shown on the timesheet header.
        var _n = new Date();
        var _p = function (v) { return (v < 10 ? '0' : '') + v; };
        var MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
        $page.variables.tsLastSynced = _p(_n.getDate()) + '-' + MON[_n.getMonth()] + '-' + _n.getFullYear() +
                                       ' ' + _p(_n.getHours()) + ':' + _p(_n.getMinutes());

        await Actions.callChain(context, { chain: 'tsSelectProjectChain' });
        await Actions.fireNotificationEvent(context, {
          summary: 'Sync Time',
          message: 'Imported ' + ok + ' timesheet header(s)' + (fail ? ', ' + fail + ' failed.' : '.') +
                   ' Click View on a row for daily lines.',
          type: fail ? 'warning' : 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Get Timesheet failed',
          message: err.message || 'Could not fetch timesheet from RitePulse.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return getTimesheetChain;
});
