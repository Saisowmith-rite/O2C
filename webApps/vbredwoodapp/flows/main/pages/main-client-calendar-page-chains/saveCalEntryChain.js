/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Upserts a calendar day via ORDS (POST calendar). Client/location names are
   * resolved to customer_id / country_id via the lookup maps; opportunity name
   * (optional) resolves to opportunity_id from the live Opportunity master.
   */
  class saveCalEntryChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var rec = $page.variables.newCalEntry || {};

      if (!rec.client || !rec.location || !rec.date) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Client, Location and Date are required.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var custId = ($page.variables.ccClientMap || {})[rec.client];
      var ctryId = ($page.variables.ccCountryMap || {})[rec.location];
      if (custId == null || ctryId == null) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Could not resolve client/location to master records.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var iso = String(rec.date).substring(0, 10);
      var oppMatch = ($page.variables.ccOppList || []).find(function (o) { return o.opportunity_name === rec.opp; });

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/upsertCalendarEntry',
          body: {
            customerId: custId, countryId: ctryId,
            opportunityId: oppMatch ? oppMatch.opportunity_id : null,
            calDate: iso, isWorkday: rec.workday === 'Yes' ? 'Y' : 'N',
            description: (rec.description && String(rec.description).trim())
              ? String(rec.description).trim()
              : (rec.workday === 'Yes' ? 'Working Day' : 'Holiday'),
            createdBy: actor
          }
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        document.getElementById('calEntryDialog').close();
        $page.variables.selectedLocation = rec.location;
        $page.variables.selectedClient = rec.client;
        await Actions.callChain(context, { chain: 'ccReloadChain' });

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved', message: 'Calendar entry for ' + iso + ' (' + rec.location + ') saved.',
          type: 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed', message: err.message || 'Failed to save calendar entry.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveCalEntryChain;
});
