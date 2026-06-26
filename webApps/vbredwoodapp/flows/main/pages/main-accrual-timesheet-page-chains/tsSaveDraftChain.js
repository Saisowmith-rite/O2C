/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Persists the monthly hours for each timesheet row via ORDS
   * (PUT timesheet/header/:id), leaving status as Draft. Rows that don't yet
   * have a server-side header (no ts_header_id) are skipped.
   */
  class tsSaveDraftChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var rows = $page.variables.tsRows || [];
      var saved = 0, failed = 0, skipped = 0;

      for (var i = 0; i < rows.length; i++) {
        var r = rows[i];
        if (!r.ts_header_id) { skipped++; continue; }
        try {
          var resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/updateTimesheetHeader',
            uriParams: { id: r.ts_header_id },
            body: {
              billableHours: r.billable, nonBillableHours: r.nonbill,
              leaveHours: r.leave, status: 'Draft', updatedBy: actor
            }
          });
          if (resp.ok) saved++; else failed++;
        } catch (e) { failed++; }
      }

      await Actions.fireNotificationEvent(context, {
        summary: failed ? 'Saved with errors' : 'Saved',
        message: 'Timesheet draft saved (' + saved + ' updated' +
                 (skipped ? ', ' + skipped + ' not yet created' : '') +
                 (failed ? ', ' + failed + ' failed' : '') + ').',
        type: failed ? 'warning' : 'confirmation', displayMode: 'transient'
      });
    }
  }

  return tsSaveDraftChain;
});
