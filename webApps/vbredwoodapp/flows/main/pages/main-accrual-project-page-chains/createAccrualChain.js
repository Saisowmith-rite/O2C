/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Create Accrual — generates (or rebuilds a Draft) accrual for this project and
   * the chosen month/year, pulling that period's submitted timesheets. The server
   * stamps a code ACL-<YYYY>-<MM>. On success the dialog closes and the accruals
   * table refreshes; the new row can then be opened.
   */
  class createAccrualChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var pk = $page.variables.ap_projPk;

      // Required fields — inline via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('caTracker')) {
        return;
      }

      // Period comes from the Month + Year dropdowns.
      var yr = parseInt($page.variables.caYear, 10);
      var mo = parseInt($page.variables.caMonth, 10);

      if (pk == null || !yr || !mo) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Period required', message: 'Select both a month and a year.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/generateAccrual',
          body: { projectId: pk, periodYear: yr, periodMonth: mo, createdBy: actor }
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        try { document.getElementById('createAccrualDialog').close(); } catch (e) { /* ignore */ }

        await Actions.fireNotificationEvent(context, {
          summary: 'Accrual created',
          message: 'Accrual ' + ((resp.body && resp.body.accrualNumber) || '') + ' created with ' +
                   ((resp.body && resp.body.lines) || 0) + ' resource line(s).',
          type: 'confirmation', displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadProjectAccrualsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Create Failed', message: err.message || 'Failed to create accrual.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return createAccrualChain;
});
