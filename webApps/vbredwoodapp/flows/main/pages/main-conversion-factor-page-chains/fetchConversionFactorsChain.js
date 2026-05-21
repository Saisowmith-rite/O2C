/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchConversionFactorsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getConversionFactors'
        });

        if (response.ok) {
          var items = response.body.items || [];
          // Sort by created_on ascending
          items.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });

          $page.variables.allConversionFactors = items;
          $page.variables.conversionFactorsADP.data = items;

          // Build distinct currency from/to LOVs
          var fromSet = {}, toSet = {};
          items.forEach(function (r) {
            if (r.currency_from) fromSet[r.currency_from] = true;
            if (r.currency_to)   toSet[r.currency_to]     = true;
          });
          var fromOpts = Object.keys(fromSet).sort().map(function (n) {
            return { value: n, label: n };
          });
          var toOpts = Object.keys(toSet).sort().map(function (n) {
            return { value: n, label: n };
          });
          $page.variables.currencyFromOptionsADP.data = fromOpts;
          $page.variables.currencyToOptionsADP.data   = toOpts;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch conversion factors: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load conversion factors.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
        $page.functions.fixOverviewPageSpacing();
        $page.functions.fixSmartSearchPlaceholder('Search Conversion Factors...');
      }
    }
  }

  return fetchConversionFactorsChain;
});
