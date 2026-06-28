/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Submits the timesheet: persists each row's hours and flips status to
   * Submitted via ORDS (PUT timesheet/header/:id). Rows without a server-side
   * header (no ts_header_id) are skipped. On a clean submit it then generates
   * the period's Revenue Accrual (POST accruals/generate) so the Accrual
   * Confirmation list/detail is populated from the submitted timesheets.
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

      // Clean submit -> roll the submitted timesheets up into the period's
      // Revenue Accrual so it shows on the Accrual Confirmation screen.
      if (!failed && done) {
        try {
          var genResp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/generateAccrual',
            body: {
              projectId:   $page.variables.ts_projPk,
              periodYear:  $page.variables.tsYear,
              periodMonth: $page.variables.tsMonth,
              createdBy:   actor
            }
          });
          if (genResp.ok) {
            await Actions.fireNotificationEvent(context, {
              summary: 'Accrual ready',
              message: 'Revenue accrual generated for this period (' +
                       ((genResp.body && genResp.body.lines) || 0) + ' resource line(s)).',
              type: 'confirmation', displayMode: 'transient'
            });
          } else {
            await Actions.fireNotificationEvent(context, {
              summary: 'Accrual not generated',
              message: (genResp.body && genResp.body.error) ||
                       'Timesheet submitted, but the revenue accrual could not be generated.',
              type: 'warning', displayMode: 'transient'
            });
          }
        } catch (e) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Accrual not generated',
            message: 'Timesheet submitted, but the revenue accrual could not be generated.',
            type: 'warning', displayMode: 'transient'
          });
        }
      }

      if (!failed) await Actions.callChain(context, { chain: 'tsSelectProjectChain' });
    }
  }

  return tsSubmitChain;
});
