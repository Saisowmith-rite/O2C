/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function num(v) { var n = parseFloat(v); return isNaN(n) ? 0 : n; }

  /**
   * Opens the daily-timesheet drilldown for a resource. Pulls that employee's
   * daily lines from RitePulse (filter=timesheet_date_filter&employee_id=…),
   * aggregates the task rows per day, upserts them into OC_TIMESHEET_LINE
   * (which rolls up to the header), then loads the lines and opens the dialog.
   */
  class tsViewChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';
      var RP_BASE   = 'https://ritepulse-dev.rite.digital/api/revenue/multiple';
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'RITEPULSE';

      var emp = $page.variables.tsViewEmp || '';
      var row = ($page.variables.tsRows || []).find(function (r) { return r.emp === emp; });

      if (!row || !row.ts_header_id) {
        await Actions.fireNotificationEvent(context, {
          summary: 'No timesheet yet',
          message: 'No saved timesheet exists for ' + (emp || 'this resource') + '. Use "Get Timesheet" first.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      $page.variables.tsViewHeaderId = row.ts_header_id;
      $page.variables.tsViewTitle = 'Daily Timesheet — ' + emp;

      // Pull this employee's daily lines from RitePulse and upsert them.
      var projCode = $page.variables.ts_projId;
      var empId = row.emp_id;
      var yr = $page.variables.tsYear, mo = $page.variables.tsMonth;
      var ym = yr + '-' + pad(mo);
      var fromDate = ym + '-01';
      var toDate   = ym + '-' + pad(new Date(yr, mo, 0).getDate());
      if (projCode && empId) {
        try {
          var url = RP_BASE + '?filter=timesheet_date_filter&project_code=' + encodeURIComponent(projCode) +
                    '&from_date=' + encodeURIComponent(fromDate) + '&to_date=' + encodeURIComponent(toDate) +
                    '&employee_id=' + encodeURIComponent(empId);
          var resp = await fetch(url, { method: 'GET', headers: { 'Accept': 'application/json' } });
          if (resp.ok) {
            var rows = await resp.json();
            var byDate = {};
            (rows || []).forEach(function (r) {
              // Only this employee's rows for the selected month.
              if (String(r.employee_id) !== String(empId)) return;
              if (String(r.date_field || '').substring(0, 7) !== ym) return;
              var d = String(r.date_field).substring(0, 10);
              if (!d) return;
              if (!byDate[d]) byDate[d] = { bill: 0, nonbill: 0, leave: 0, tasks: [] };
              byDate[d].bill    += num(r.billable_hours);
              byDate[d].nonbill += num(r.non_billable_hours);
              byDate[d].leave   += num(r.leave);
              if (r.task_name) byDate[d].tasks.push(r.task_name);
            });
            var ds = Object.keys(byDate);
            for (var i = 0; i < ds.length; i++) {
              var g = byDate[ds[i]];
              try {
                await fetch(ORDS_BASE + '/oc/accrual/timesheet/lines/import/' + row.ts_header_id, {
                  method: 'POST', headers: { 'Content-Type': 'application/json' },
                  body: JSON.stringify({
                    entryDate: ds[i], billableHours: g.bill, nonBillableHours: g.nonbill,
                    isLeave: g.leave > 0 ? 'Y' : 'N', remarks: g.tasks.join('; '), createdBy: actor
                  })
                });
              } catch (x) { /* skip this day on failure */ }
            }
          }
        } catch (e) { /* CORS / fetch failure — fall back to whatever is already in the DB */ }
      }

      await Actions.callChain(context, { chain: 'loadTsLinesChain' });
      var dlg = document.getElementById('tsLinesDialog');
      if (dlg) dlg.open();
    }
  }

  return tsViewChain;
});
