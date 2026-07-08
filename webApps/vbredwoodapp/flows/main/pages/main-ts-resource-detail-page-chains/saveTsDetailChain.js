/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function num(v) { var n = parseFloat(v); return isNaN(n) ? 0 : n; }

  /**
   * Saves the (manually edited) per-day timesheet rows back to
   * OC_TIMESHEET_LINE for this resource's monthly header, which rolls the
   * totals up to OC_TIMESHEET_HEADER. Requires the employeeHeaderId passed in
   * from the Timesheet grid (the row must have been synced/created first).
   */
  class saveTsDetailChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';

      var headerId = $page.variables.employeeHeaderId;
      var rows = $page.variables.tsdLines || [];

      if (!headerId) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Cannot save',
          message: 'No saved timesheet exists for this resource yet. Use "Sync Time" on the Timesheet page first.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (!rows.length) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Nothing to save', message: 'There are no rows for the selected range.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var ok = 0, fail = 0;
      var totB = 0, totN = 0, totL = 0, totRev = 0;
      var rate = num($page.variables.billRate);
      var sym = $page.variables.currencySym || '';

      for (var i = 0; i < rows.length; i++) {
        var r = rows[i];
        var b = num(r.billable_hours), n = num(r.non_billable_hours), l = num(r.leave);
        totB += b; totN += n; totL += l; totRev += b * rate;
        var remarks = (r.tasks || [])
          .map(function (t) { return t.task_name; })
          .filter(function (x) { return x && x !== '—'; })
          .join('; ');
        try {
          var resp = await fetch(ORDS_BASE + '/oc/accrual/timesheet/lines/import/' + headerId, {
            method: 'POST', headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({
              entryDate: r.rowKey, billableHours: b, nonBillableHours: n,
              isLeave: l > 0 ? 'Y' : 'N', remarks: remarks, createdBy: actor
            })
          });
          if (resp.ok) { ok++; } else { fail++; }
        } catch (e) { fail++; }
      }

      // Reflect the edited totals in the summary cards.
      $page.variables.tsdTotBill = totB;
      $page.variables.tsdTotNonBill = totN;
      $page.variables.tsdTotLeave = totL;
      $page.variables.tsdTotRevenue = sym + (Math.round(totRev)).toLocaleString('en-US');

      await Actions.fireNotificationEvent(context, {
        summary: fail ? 'Saved with errors' : 'Saved',
        message: 'Saved ' + ok + ' day(s)' + (fail ? ', ' + fail + ' failed.' : '.'),
        type: fail ? 'warning' : 'confirmation', displayMode: 'transient'
      });
    }
  }

  return saveTsDetailChain;
});
