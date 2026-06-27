/* Copyright (c) 2026, Oracle and/or its affiliates */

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
          endpoint: 'oc_lov/lovActiveItems',
          queryParams: { nocache: Date.now() }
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

        var countryResp = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovActiveCountries'
        });
        if (countryResp.ok) {
          var countryOpts = (countryResp.body.items || []).map(function(c) {
            return { value: c.country_name, label: c.country_name };
          });
          $page.variables.countriesADP.data = countryOpts;
          // Plain {value,label} array for the Location multi-select (oj-combobox-many takes a plain array, not a DataProvider).
          $page.variables.locationOptions = countryOpts;
        }

        var oppResp = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovOpportunities'
        });
        if (oppResp.ok) {
          var oppItems = oppResp.body.items || [];
          // Keep the full list; the Opportunity dropdown shows only the selected
          // client's opportunities (filtered here on load and on client change).
          $page.variables.allOpportunitiesRaw = oppItems;
          var cid = $page.variables.headerRecord && $page.variables.headerRecord.clientId;
          $page.variables.opportunitiesADP.data = cid
            ? oppItems.filter(function (o) { return Number(o.client_id) === Number(cid); })
            : oppItems;
        }

        $page.variables.revenueModelsADP.data = [
          { model_code: 'Volume',      display_name: 'Volume' },
          { model_code: 'Labor / T&M', display_name: 'Labor / T&M' },
          { model_code: 'Capacity',    display_name: 'Capacity' },
          { model_code: 'Milestone',   display_name: 'Milestone' }
        ];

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
