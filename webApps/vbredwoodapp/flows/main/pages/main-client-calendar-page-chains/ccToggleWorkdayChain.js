/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Flips a day's workday flag and persists it via ORDS (POST calendar upsert),
   * then reloads the calendar for the current client/location/period.
   */
  class ccToggleWorkdayChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var d = $page.variables.pendingToggleDate;
      $page.variables.pendingToggleDate = '';
      if (!d) return;

      var custId = ($page.variables.ccClientMap || {})[$page.variables.selectedClient];
      var ctryId = ($page.variables.ccCountryMap || {})[$page.variables.selectedLocation];
      if (custId == null || ctryId == null) return;

      var row = ($page.variables.calendarADP.data || []).find(function (r) { return r.date === d; });
      var newWork = !(row && row.work);

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/upsertCalendarEntry',
          body: {
            customerId: custId, countryId: ctryId,
            calDate: d, isWorkday: newWork ? 'Y' : 'N',
            description: newWork ? 'Working Day' : 'Holiday',
            updatedBy: actor
          }
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }
        await Actions.callChain(context, { chain: 'ccReloadChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Update Failed', message: err.message || 'Failed to update workday.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return ccToggleWorkdayChain;
});
