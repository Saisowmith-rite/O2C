/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadRateCardsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/listRateCards'
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = response.body.items || [];

        // items.sort(function(a, b) {
        //   return (b.created_on || '').localeCompare(a.created_on || '');
        // });





        $page.variables.allRateCards = items;
        $page.variables.rateCardsADP.data = items;

        // Build distinct-value LOVs for smart search filters
        var seenClients = {};
        var seenCurrencies = {};
        var seenCreatedBy = {};
        var clients = [];
        var currencies = [];
        var createdBys = [];
        for (var i = 0; i < items.length; i++) {
          var cn = items[i].client_name;
          if (cn && !seenClients[cn]) { seenClients[cn] = true; clients.push({ value: cn, label: cn }); }
          var cc = items[i].currency_code;
          if (cc && !seenCurrencies[cc]) { seenCurrencies[cc] = true; currencies.push({ value: cc, label: cc }); }
          var cb = items[i].created_by;
          if (cb && !seenCreatedBy[cb]) { seenCreatedBy[cb] = true; createdBys.push({ value: cb, label: cb }); }
        }
        clients.sort(function(a, b)    { return a.label.localeCompare(b.label); });
        currencies.sort(function(a, b) { return a.label.localeCompare(b.label); });
        createdBys.sort(function(a, b) { return a.label.localeCompare(b.label); });

        $page.variables.clientOptionsADP.data    = clients;
        $page.variables.currencyOptionsADP.data  = currencies;
        $page.variables.createdByOptionsADP.data = createdBys;
        // rcNumberOptionsADP and opportunityOptionsADP are built automatically
        // via allRateCards.onValueChanged → buildSmartFilterOptionsChain
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load rate cards.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
        $page.functions.fixOverviewPageSpacing();
        $page.functions.fixSmartSearchPlaceholder('Search Rate Cards...');
      }
    }
  }

  return loadRateCardsChain;
});
