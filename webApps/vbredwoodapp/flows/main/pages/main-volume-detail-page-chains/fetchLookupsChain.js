/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchLookupsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        var custResp = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovActiveCustomers'
        });
        if (custResp.ok) {
          $page.variables.customersADP.data = custResp.body.items || [];
        }

        var currResp = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovActiveCurrencies'
        });
        if (currResp.ok) {
          // Deduplicate currencies by currency_code (LOV may return one per country)
          var rawCurrencies = currResp.body.items || [];
          var seen = {};
          var uniqueCurrencies = [];
          for (var c = 0; c < rawCurrencies.length; c++) {
            var code = rawCurrencies[c].currency_code;
            if (!seen[code]) {
              seen[code] = true;
              uniqueCurrencies.push(rawCurrencies[c]);
            }
          }
          $page.variables.currenciesADP.data = uniqueCurrencies;
        }

        var itemResp = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovActiveItems'
        });
        if (itemResp.ok) {
          $page.variables.itemsADP.data = itemResp.body.items || [];
        }

        var unitResp = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovActiveUnits'
        });
        if (unitResp.ok) {
          $page.variables.unitsADP.data = unitResp.body.items || [];
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Warning',
          message: 'Some lookups failed to load: ' + (err.message || ''),
          type: 'warning',
          displayMode: 'transient'
        });
      }
    }
  }

  return fetchLookupsChain;
});
