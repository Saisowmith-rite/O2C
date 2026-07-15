/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function num(v) { var n = parseFloat(v); return isNaN(n) ? 0 : n; }

  /**
   * "Sync Time" — a two-step sync, run one after the other:
   *   Step 1: pull the project's resource allocations from RitePulse and upsert
   *           them into OC_RESOURCE_ALLOCATION (same as Resource Allocation's
   *           "Get Resources"). The timesheet import below needs these.
   *   Step 2: pull the project's timesheet detail from RitePulse and upsert one
   *           OC_TIMESHEET_HEADER per employee for the selected month.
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
      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
      var RP_BASE   = 'https://ritepulse-dev.rite.digital/api/revenue/multiple';
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'RITEPULSE';

      // Once the month is Submitted or Approved it is locked: no re-sync, no
      // value changes. (The button is also hidden in that state; this is a
      // hard guard so Sync Time can never overwrite a submitted period.)
      var lockedStatus = $page.variables.tsPeriodStatus;
      if (lockedStatus === 'Submitted' || lockedStatus === 'Approved') {
        await Actions.fireNotificationEvent(context, {
          summary: 'Timesheet locked',
          message: 'This month is ' + lockedStatus + ' — Sync Time is disabled and hours cannot be changed.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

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

      // ── Step 1: pull & allocate the project's resources first ──────────────
      // RitePulse resource_allocation_line_item → oc_resource_allocation. The
      // timesheet import (Step 2) needs these allocations (it resolves each
      // employee's allocation_id), so Sync Time always syncs resources first,
      // then the time — one after the other.
      var resOk = 0, resFail = 0;
      try {
        var raUrl = RP_BASE + '?filter=resource_allocation_line_item&project_code=' + encodeURIComponent(projCode);
        var raResp = await fetch(raUrl, { method: 'GET', headers: { 'Accept': 'application/json' } });
        if (raResp.ok) {
          var raRows = await raResp.json();
          if (Array.isArray(raRows)) {
            for (var ri = 0; ri < raRows.length; ri++) {
              var rr = raRows[ri];
              var rBody = {
                employeeName: rr.employee_name, employeeId: rr.employee_id,
                roleName: rr.role_name, clientRole: rr.client_role, grade: rr.grade, skill: rr.skill,
                country: rr.country, currency: rr.rate_card_currency, billingStatus: rr.billing_status,
                resourceType: rr.resource_type, allocationStart: rr.allocation_start_date,
                allocationEnd: rr.allocation_end_date, billableHrsPerDay: rr.billable_hours_per_day,
                allocationPct: rr.allocation_pct, corpCostApi: rr.corporate_cost_per_hr, createdBy: actor
              };
              try {
                var rImp = await fetch(ORDS_BASE + '/oc/accrual/projects/' + projPk + '/resources/import', {
                  method: 'POST', headers: { 'Content-Type': 'application/json' }, body: JSON.stringify(rBody)
                });
                if (rImp.ok) { resOk++; } else { resFail++; }
              } catch (re) { resFail++; }
            }
          }
        }
      } catch (rex) { /* resource pull failed; Step 2 will still run and report if it can't proceed */ }

      // ── Step 2: pull the time for those resources ──────────────────────────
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
        var notAllocated = [];      // employee names the DB has no allocation for
        var otherReasons = [];      // any other unique error text from the handler
        var handlerMissing = false; // 404 — import endpoint not deployed
        var networkErr = false;     // fetch threw (network / CORS)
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
            if (ir.ok) { ok++; continue; }
            fail++;
            if (ir.status === 404) { handlerMissing = true; continue; }
            // Surface the handler's own error text (e.g. "No resource allocation…").
            var errMsg = '';
            try { var ej = await ir.json(); errMsg = (ej && ej.error) ? String(ej.error) : ''; } catch (pe) { errMsg = ''; }
            if (/no resource allocation/i.test(errMsg)) {
              notAllocated.push(e.employeeName || e.employeeId);
            } else {
              var reason = errMsg || ('HTTP ' + ir.status);
              if (otherReasons.indexOf(reason) === -1) otherReasons.push(reason);
            }
          } catch (x) { fail++; networkErr = true; }
        }

        // Stamp the last-sync time shown on the timesheet header.
        var _n = new Date();
        var _p = function (v) { return (v < 10 ? '0' : '') + v; };
        var MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
        $page.variables.tsLastSynced = _p(_n.getDate()) + '-' + MON[_n.getMonth()] + '-' + _n.getFullYear() +
                                       ' ' + _p(_n.getHours()) + ':' + _p(_n.getMinutes());

        await Actions.callChain(context, { chain: 'tsSelectProjectChain' });

        var periodLabel = MON[mo - 1] + ' ' + yr;
        var resNote = resOk ? ('Allocated ' + resOk + ' resource' + (resOk === 1 ? '' : 's') + '. ') : '';
        if (fail === 0) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Timesheet synced',
            message: resNote + 'Synced time for ' + ok + ' resource' + (ok === 1 ? '' : 's') + ' for ' + periodLabel +
                     '. Click View on a row for daily lines.',
            type: 'confirmation', displayMode: 'transient'
          });
        } else if (!ok && notAllocated.length && !handlerMissing && !networkErr && !otherReasons.length) {
          // No timesheet data available for any resource this period — Sync Time
          // already pulls the allocations, so keep the message plain.
          await Actions.fireNotificationEvent(context, {
            summary: 'Timesheet',
            message: 'Resources Timesheet not available',
            type: 'warning', displayMode: 'transient'
          });
        } else {
          // Mixed / other failures — surface the specific reason(s).
          var parts = [];
          if (notAllocated.length) parts.push('Resources Timesheet not available');
          if (handlerMissing) parts.push('The timesheet import service was not found (endpoint not deployed) — contact your administrator.');
          if (networkErr) parts.push('Could not reach the import service (network / CORS).');
          if (otherReasons.length) parts.push(otherReasons.slice(0, 2).join('; '));

          await Actions.fireNotificationEvent(context, {
            summary: ok ? 'Synced with issues' : 'Timesheet not synced',
            message: resNote +
                     (ok ? 'Synced time for ' + ok + ' resource' + (ok === 1 ? '' : 's') + '; ' : '') +
                     (parts.join(' ') || 'Unknown error.'),
            type: ok ? 'warning' : 'error', displayMode: ok ? 'transient' : 'persist'
          });
        }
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
