/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Submit Timesheet (T&M day-level). Saves the per-day edits (which roll up to
   * this resource's monthly OC_TIMESHEET_HEADER), then flips that header to
   * Submitted. The monthly Timesheet page marks the whole period Submitted only
   * once every resource's header is Submitted. T&M is submitted per resource
   * here because its hours are adjusted at day level.
   */
  class tsdSubmitChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var headerId = $page.variables.employeeHeaderId;

      if (!headerId) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Cannot submit',
          message: 'No saved timesheet exists for this resource yet. Use "Sync Time" on the Timesheet page first.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      // 1. Persist the day edits — saveTsDetailChain also refreshes the period totals
      //    (tsdTotBill / tsdTotNonBill / tsdTotLeave) and rolls them into the header.
      await Actions.callChain(context, { chain: 'saveTsDetailChain' });

      // 2. Mark this resource's monthly header Submitted.
      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/updateTimesheetHeader',
          uriParams: { id: headerId },
          body: {
            billableHours:    $page.variables.tsdTotBill,
            nonBillableHours: $page.variables.tsdTotNonBill,
            leaveHours:       $page.variables.tsdTotLeave,
            status:           'Submitted',
            updatedBy:        actor
          }
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Submitted',
          message: 'Timesheet submitted for ' + ($page.variables.employeeName || 'this resource') + '.',
          type: 'confirmation', displayMode: 'transient'
        });

        // 3. Return to the Timesheet page so the updated status is visible.
        await Actions.callChain(context, { chain: 'tsdBackChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Submit Failed',
          message: (err && err.message) || 'Failed to submit the timesheet.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return tsdSubmitChain;
});
