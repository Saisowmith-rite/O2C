/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCountriesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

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

          $page.variables.allCountries = countries;
          $page.variables.countriesADP.data = countries;

          // Build distinct continent LOV from loaded countries
          var contSet = {};
          countries.forEach(function (c) {
            if (c.continent) contSet[c.continent] = true;
          });
          var contOpts = Object.keys(contSet).sort().map(function (n) {
            return { value: n, label: n };
          });
          $page.variables.continentOptionsADP.data = contOpts;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch countries: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load countries.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
        $page.functions.fixSmartSearchPlaceholder('Search Countries...');
        $page.functions.keepSmartSearchChipsVisible();
      }
    }
  }

  return fetchCountriesChain;
});
