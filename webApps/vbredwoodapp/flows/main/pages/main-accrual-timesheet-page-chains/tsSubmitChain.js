/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Submits the timesheet: persists each row's hours and flips status to
   * Submitted via ORDS (PUT timesheet/header/:id). Rows without a server-side
   * header (no ts_header_id) are skipped. Accruals are NOT created here — they
   * are created explicitly from the Accrual Confirmation screen (Create Accrual),
   * which pulls these submitted timesheets for the chosen period.
   */
  class tsSubmitChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var rows = $page.variables.tsRows || [];
      var done = 0, failed = 0, skipped = 0;

      for (var i = 0; i < rows.length; i++) {
        var r = rows[i];
        if (!r.ts_header_id) { skipped++; continue; }
        try {
          var resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/updateTimesheetHeader',
            uriParams: { id: r.ts_header_id },
            body: {
              billableHours: r.billable, nonBillableHours: r.nonbill,
              leaveHours: r.leave, status: 'Submitted', updatedBy: actor
            }
          });
          if (resp.ok) done++; else failed++;
        } catch (e) { failed++; }
      }

      await Actions.fireNotificationEvent(context, {
        summary: failed ? 'Submitted with errors' : 'Submitted',
        message: 'Timesheet submitted (' + done + ' rows' +
                 (skipped ? ', ' + skipped + ' not yet created' : '') +
                 (failed ? ', ' + failed + ' failed' : '') + ').',
        type: failed ? 'warning' : 'confirmation', displayMode: 'transient'
      });

      if (!failed) await Actions.callChain(context, { chain: 'tsSelectProjectChain' });
    }
  }

  return tsSubmitChain;
});
