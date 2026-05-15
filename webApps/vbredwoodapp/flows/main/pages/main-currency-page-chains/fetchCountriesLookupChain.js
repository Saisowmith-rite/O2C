/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCountriesLookupChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCountries'
        });

        if (response.ok) {
          var countries = response.body.items || [];
          // Sort by created_on ascending
          countries.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });
          $page.variables.countriesADP.data = countries;

          // Build a lookup map: country_id -> country_name
          var map = {};
          countries.forEach(function (c) {
            map[c.country_id] = c.country_name;
          });
          $page.variables.countriesMap = map;
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load countries.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return fetchCountriesLookupChain;
});
