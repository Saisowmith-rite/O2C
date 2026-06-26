/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Creates a monthly timesheet header (POST timesheet) for each active resource
   * allocation on the selected project that doesn't already have one for the
   * period. Gives the screen rows to edit when timesheets haven't been seeded.
   */
  class generateTimesheetsChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var projPk = $page.variables.ts_projPk;
      var yr = $page.variables.tsYear;
      var mo = $page.variables.tsMonth;
      if (!projPk) return;

      try {
        const [resRes, hdrRes] = await Promise.all([
          Actions.callRest(context, { endpoint: 'oc_accrual/getProjectResources', uriParams: { id: projPk } }),
          Actions.callRest(context, { endpoint: 'oc_accrual/getTimesheetHeaders', uriParams: { projectId: projPk, year: yr, month: mo } })
        ]);
        var allocations = (resRes.ok && resRes.body.items) ? resRes.body.items : [];
        var existing = {};
        ((hdrRes.ok && hdrRes.body.items) ? hdrRes.body.items : []).forEach(function (h) { existing[h.allocation_id] = true; });

        var created = 0, failed = 0, skipped = 0;
        for (var i = 0; i < allocations.length; i++) {
          var a = allocations[i];
          if (existing[a.allocation_id]) { skipped++; continue; }
          try {
            var resp = await Actions.callRest(context, {
              endpoint: 'oc_accrual/createTimesheet',
              body: {
                projectId: projPk, allocationId: a.allocation_id,
                employeeId: a.employee_id, employeeName: a.employee_name,
                billingStatus: a.billing_status, periodYear: yr, periodMonth: mo,
                clientRole: a.client_role_name, billRatePerHr: a.bill_rate_per_hr,
                createdBy: actor
              }
            });
            if (resp.ok) created++; else failed++;
          } catch (e) { failed++; }
        }

        await Actions.fireNotificationEvent(context, {
          summary: failed ? 'Generated with errors' : 'Timesheets ready',
          message: created + ' created, ' + skipped + ' already existed' + (failed ? ', ' + failed + ' failed' : '') + '.',
          type: failed ? 'warning' : 'confirmation', displayMode: 'transient'
        });
        await Actions.callChain(context, { chain: 'tsSelectProjectChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Generate Failed', message: err.message || 'Failed to generate timesheets.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return generateTimesheetsChain;
});
