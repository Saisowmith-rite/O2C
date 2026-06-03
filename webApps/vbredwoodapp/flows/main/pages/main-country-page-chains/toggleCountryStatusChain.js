/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleCountryStatusChain extends ActionChain {

    async run(context, { countryId, currentStatus } = {}) {
      const { $page } = context;

      if (!countryId) return;

      var newStatus    = (currentStatus === 'Active') ? 'Inactive' : 'Active';
      var actor        = (context.$application && context.$application.variables && context.$application.variables.currentEmail) || 'VBCS_USER';
      var countryRow   = ($page.variables.allCountries || []).find(function(c) { return c.country_id === countryId; });
      var countryLabel = countryRow ? countryRow.country_name : String(countryId);

      try {
        // const response2 = await Actions.callRest(context, {
        //   endpoint: 'oc_masters/updateExistingCountry',
        // });
        
        // const response = await Actions.callRest(context, {
        //   endpoint: 'oc_masters/updateCountry',
        // });
        
        // debugger;
        
        // debugger;
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/updateExistingCountry',
          uriParams: { country_id: countryId },
          body: { status: newStatus }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Country status changed to ' + newStatus + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        try {
          await Actions.callRest(context, {
            endpoint: 'oc_masters/createCustomerAudit',
            body: {
              entityType:  'Country',
              entityId:    countryId,
              entityName:  countryLabel,
              action:      'Status Changed',
              oldValue:    currentStatus,
              newValue:    newStatus,
              performedBy: actor
            }
          });
        } catch (e) { console.warn('[audit] Failed to log country status toggle:', e); }

        var countries = $page.variables.allCountries || [];
        var idx = countries.findIndex(function(c) { return c.country_id === countryId; });
        if (idx !== -1) { countries[idx].status = newStatus; }
        var updated = countries.slice();
        $page.variables.allCountries = updated;
        $page.variables.countriesADP.data = updated;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to toggle country status.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return toggleCountryStatusChain;
});
