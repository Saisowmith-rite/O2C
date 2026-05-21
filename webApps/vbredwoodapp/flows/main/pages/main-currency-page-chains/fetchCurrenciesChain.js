/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCurrenciesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCurrencies'
        });

        if (response.ok) {
          var currencies = response.body.items || [];
          // Sort by created_on ascending
          currencies.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });

          var countriesMap = $page.variables.countriesMap || {};

          // Enrich each currency with country_name from the lookup map
          currencies.forEach(function (c) {
            c.country_name = countriesMap[c.country_id] || '';
          });

          $page.variables.allCurrencies = currencies;
          $page.variables.currenciesADP.data = currencies;

          // Build distinct country LOV from loaded currencies
          var countrySet = {};
          currencies.forEach(function (c) {
            if (c.country_name) countrySet[c.country_name] = true;
          });
          var countryOpts = Object.keys(countrySet).sort().map(function (n) {
            return { value: n, label: n };
          });
          $page.variables.countryOptionsADP.data = countryOpts;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch currencies: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load currencies.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
        $page.functions.fixOverviewPageSpacing();
        $page.functions.fixSmartSearchPlaceholder('Search Currencies...');
      }
    }
  }

  return fetchCurrenciesChain;
});
