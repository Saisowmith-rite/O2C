/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Persists the daily lines: existing rows (ts_line_id) -> PUT update,
   * new rows -> POST create under the current header. The header rollup
   * trigger recomputes monthly totals, so we refresh both grids after.
   */
  class saveTsLinesChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var headerId = $page.variables.tsViewHeaderId;
      var rows = $page.variables.tsLines || [];
      var ok = 0, failed = 0, skipped = 0;

      for (var i = 0; i < rows.length; i++) {
        var r = rows[i];
        try {
          var resp;
          if (r.ts_line_id) {
            resp = await Actions.callRest(context, {
              endpoint: 'oc_accrual/updateTimesheetLine',
              uriParams: { lineId: r.ts_line_id },
              body: {
                billableHours: r.billable_hours, nonBillableHours: r.non_billable_hours,
                isLeave: r.is_leave || 'N', remarks: r.remarks, updatedBy: actor
              }
            });
          } else {
            if (!r.entry_date) { skipped++; continue; }  // a blank new row
            resp = await Actions.callRest(context, {
              endpoint: 'oc_accrual/createTimesheetLine',
              uriParams: { headerId: headerId },
              body: {
                entryDate: String(r.entry_date).substring(0, 10),
                billableHours: r.billable_hours, nonBillableHours: r.non_billable_hours,
                isLeave: r.is_leave || 'N', remarks: r.remarks, createdBy: actor
              }
            });
          }
          if (resp.ok) ok++; else failed++;
        } catch (e) { failed++; }
      }

      await Actions.fireNotificationEvent(context, {
        summary: failed ? 'Saved with errors' : 'Saved',
        message: 'Daily lines saved (' + ok + ' ok' +
                 (skipped ? ', ' + skipped + ' blank skipped' : '') +
                 (failed ? ', ' + failed + ' failed' : '') + ').',
        type: failed ? 'warning' : 'confirmation', displayMode: 'transient'
      });

      await Actions.callChain(context, { chain: 'loadTsLinesChain' });
      // Header billable/non-billable totals were rolled up by the DB trigger.
      await Actions.callChain(context, { chain: 'tsSelectProjectChain' });
    }
  }

  return saveTsLinesChain;
});
