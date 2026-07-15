/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Approver action — approves every Submitted row for the period, flipping its
   * status to Approved (final, locked). Only rows currently Submitted are touched.
   */
  class tsApproveChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'APPROVER';
      var rows = $page.variables.tsRows || [];
      var done = 0, failed = 0;

      for (var i = 0; i < rows.length; i++) {
        var r = rows[i];
        if (!r.ts_header_id || r.status !== 'Submitted') continue;
        try {
          var resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/updateTimesheetHeader',
            uriParams: { id: r.ts_header_id },
            body: {
              billableHours: r.billable, nonBillableHours: r.nonbill,
              leaveHours: r.leave, status: 'Approved', updatedBy: actor
            }
          });
          if (resp.ok) done++; else failed++;
        } catch (e) { failed++; }
      }

      await Actions.fireNotificationEvent(context, {
        summary: failed ? 'Approved with errors' : 'Approved',
        message: done + ' resource timesheet(s) approved' + (failed ? ', ' + failed + ' failed.' : '.'),
        type: failed ? 'warning' : 'confirmation', displayMode: 'transient'
      });

      if (!failed) await Actions.callChain(context, { chain: 'tsSelectProjectChain' });
    }
  }

  return tsApproveChain;
});
