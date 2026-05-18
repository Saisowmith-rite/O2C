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

        // Build distinct-value LOVs for dropdown filters
        var seenClients = {};
        var seenCurrencies = {};
        var seenCreatedBy = {};
        var seenRCNumbers = {};
        var seenOpportunities = {};
        var clients = [];
        var currencies = [];
        var createdBys = [];
        var rcNumbers = [];
        var opportunities = [];
        for (var i = 0; i < items.length; i++) {
          var cn = items[i].client_name;
          if (cn && !seenClients[cn]) { seenClients[cn] = true; clients.push({ value: cn, label: cn }); }
          var cc = items[i].currency_code;
          if (cc && !seenCurrencies[cc]) { seenCurrencies[cc] = true; currencies.push({ value: cc, label: cc }); }
          var cb = items[i].created_by;
          if (cb && !seenCreatedBy[cb]) { seenCreatedBy[cb] = true; createdBys.push({ value: cb, label: cb }); }
          var rn = items[i].rate_card_number;
          if (rn && !seenRCNumbers[rn]) { seenRCNumbers[rn] = true; rcNumbers.push({ value: rn, label: rn }); }
          var op = items[i].opportunity_name;
          if (op && !seenOpportunities[op]) { seenOpportunities[op] = true; opportunities.push({ value: op, label: op }); }
        }
        clients.sort(function(a, b)      { return a.label.localeCompare(b.label); });
        currencies.sort(function(a, b)   { return a.label.localeCompare(b.label); });
        createdBys.sort(function(a, b)   { return a.label.localeCompare(b.label); });
        rcNumbers.sort(function(a, b)    { return a.label.localeCompare(b.label); });
        opportunities.sort(function(a, b){ return a.label.localeCompare(b.label); });

        $page.variables.clientOptionsADP.data      = clients;
        $page.variables.currencyOptionsADP.data    = currencies;
        $page.variables.createdByOptionsADP.data   = createdBys;
        $page.variables.rcNumberOptionsADP.data    = rcNumbers;
        $page.variables.opportunityOptionsADP.data = opportunities;

        // Apply current filters (no-op on first load since all filters are null/empty)
        await Actions.callChain(context, { chain: 'applyFiltersChain' });

        // Scroll wrapper to end so Actions column is visible without manual scroll
        setTimeout(function() {
          var w = document.querySelector('.oc-table-wrapper');
          if (w) w.scrollLeft = w.scrollWidth;
        }, 300);

                // Page load: set data directly from API (descending order preserved)
        // $page.variables.rateCardsADP.data = items;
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
      }
    }
  }

  return loadRateCardsChain;
});
