/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteCountryChain extends ActionChain {

    async run(context, { countryId } = {}) {
      const { $page, $current, $variables } = context;

      if (!countryId) return;

      var actor      = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var countryRow = ($page.variables.allCountries || []).find(function(c) { return c.country_id === countryId; });
      var countryLabel = countryRow ? countryRow.country_name : String(countryId);

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteCountry',
          uriParams: { country_id: countryId }
        });

        if (response.ok || response.status === 204) {
          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Country',
                entityId:    countryId,
                entityName:  countryLabel,
                action:      'Deleted',
                oldValue:    countryRow ? 'Name: ' + countryRow.country_name + ' | Code: ' + countryRow.country_code : null,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log country delete:', e); }

          await Actions.fireNotificationEvent(context, {
            summary: 'Success',
            message: 'Country deleted.',
            type: 'confirmation',
            displayMode: 'transient'
          });

          await Actions.callChain(context, { chain: 'fetchCountriesChain' });
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to delete country because child records found for ' + $page.variables.selectedCountryName,
            type: 'error',
            displayMode: 'transient',
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete country.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return deleteCountryChain;
});
