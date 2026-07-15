/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Persists a single day's working/holiday status (and holiday type) for the
   * selected client + location via ORDS (upsert MERGE on customer+country+date).
   * Unlike the old blind toggle, this keeps the holiday type the user entered.
   */
  class saveSetDayChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var rec = $page.variables.setDayRecord || {};

      var custId = ($page.variables.ccClientMap || {})[$page.variables.selectedClient];
      var ctryId = ($page.variables.ccCountryMap || {})[$page.variables.selectedLocation];
      if (custId == null || ctryId == null || !rec.iso) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Select a client and location first.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var isWork = rec.workday === 'Yes';
      var desc = (rec.description && String(rec.description).trim())
        ? String(rec.description).trim()
        : (isWork ? 'Working Day' : 'Holiday');

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/upsertCalendarEntry',
          body: {
            customerId: custId, countryId: ctryId,
            calDate: rec.iso, isWorkday: isWork ? 'Y' : 'N',
            description: desc, updatedBy: actor
          }
        });
        if (!resp.ok) throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);

        document.getElementById('setDayDialog').close();
        await Actions.callChain(context, { chain: 'ccReloadChain' });
        await Actions.fireNotificationEvent(context, {
          summary: 'Saved', message: rec.dateLabel + ' set to ' + (isWork ? 'Working Day' : ('Holiday — ' + desc)) + '.',
          type: 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed', message: err.message || 'Failed to update the day.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveSetDayChain;
});
