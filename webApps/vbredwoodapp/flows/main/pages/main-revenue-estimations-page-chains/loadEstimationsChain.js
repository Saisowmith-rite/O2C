/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadEstimationsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        // Load estimations, master clients, master currencies, opportunities, and
        // rate cards in parallel. Rate cards carry client_name + revenue_model,
        // which drive the New Estimation dialog's revenue-model -> client filter.
        var [response, clientsResp, currenciesResp, oppsResp, rateCardsResp] = await Promise.all([
          Actions.callRest(context, { endpoint: 'oc_estimation/listEstimations' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCustomers' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCurrencies' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovOpportunities' }),
          Actions.callRest(context, { endpoint: 'oc_ratecard/listRateCards' })
        ]);

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = response.body.items || [];

        $page.variables.allEstimations      = items;
        $page.variables.estimationsADP.data = items;

        // Keep the raw rate cards — they carry the authoritative
        // (client_name, opportunity_name, revenue_model, rate_card_id, currency,
        // dates) tuples used to build the New Estimation dialog's Opportunity
        // dropdown (see filterOpportunitiesChain).
        var rateCards = rateCardsResp.ok ? (rateCardsResp.body.items || []) : [];
        $page.variables.rateCardsRaw = rateCards;

        // Build client_name -> [revenue_model,...] from RATE CARDS ONLY, to stay
        // consistent with the Opportunity dropdown (also rate-card sourced). This
        // guarantees every client shown for a revenue model has at least one rate
        // card -> at least one selectable opportunity (no dead-ends). Estimations
        // are intentionally NOT used here: a client with only an estimation (no
        // rate card) for a model would otherwise appear with no opportunities.
        var clientModelMap = {};
        var addModel = function (map, key, model) {
          if (!key || !model) { return; }
          if (!map[key]) { map[key] = []; }
          if (map[key].indexOf(model) === -1) { map[key].push(model); }
        };
        rateCards.forEach(function(rc) { addModel(clientModelMap, rc.client_name, rc.revenue_model); });
        $page.variables.clientModelMap = clientModelMap;

        // Populate New Estimation dialog dropdowns from master data
        if (clientsResp.ok) {
          var rawCustomers = clientsResp.body.items || [];
          $page.variables.masterCustomersRaw = rawCustomers;
          var masterClients = rawCustomers.map(function(c) {
            return { value: c.customer_name, label: c.customer_name };
          });
          masterClients.sort(function(a, b) { return a.label.localeCompare(b.label); });
          // Full client list (source of truth) + the displayed list. Client is the
          // top-level driver in the New dialog: picking one narrows the Revenue Model
          // options (filterModelsByClientChain) and then the Opportunity options.
          $page.variables.clientOptionsAllRaw      = masterClients;
          $page.variables.clientOptionsForNew.data = masterClients;
        }

        if (oppsResp.ok) {
          // Master opportunity list — used by the Edit dialog and to resolve a
          // rate card's opportunity_name back to its canonical opportunity_id.
          $page.variables.opportunityOptionsForNew.data = oppsResp.body.items || [];
        }

        // Seed the New dialog's Opportunity options (rate-card sourced). With no
        // revenue model / client selected this yields every rate-card opportunity;
        // it is re-narrowed whenever newEst_model / newEst_client change.
        await Actions.callChain(context, { chain: 'filterOpportunitiesChain' });

        if (currenciesResp.ok) {
          var masterCurrencies = (currenciesResp.body.items || []).map(function(c) {
            return { value: c.currency_code, label: c.currency_code };
          });
          masterCurrencies.sort(function(a, b) { return a.label.localeCompare(b.label); });
          $page.variables.currencyOptionsForNew.data = masterCurrencies;
        }

        // Build Smart Search filter options from existing estimations
        var seenClients    = {};
        var seenCurrencies = {};
        var seenCreatedBy  = {};
        var clients    = [];
        var currencies = [];
        var createdBys = [];

        for (var i = 0; i < items.length; i++) {
          var cn = items[i].client_name;
          if (cn && !seenClients[cn])    { seenClients[cn] = true;    clients.push({ value: cn, label: cn }); }
          var cc = items[i].currency_code;
          if (cc && !seenCurrencies[cc]) { seenCurrencies[cc] = true; currencies.push({ value: cc, label: cc }); }
          var cb = items[i].created_by;
          if (cb && !seenCreatedBy[cb])  { seenCreatedBy[cb] = true;  createdBys.push({ value: cb, label: cb }); }
        }

        clients.sort(function(a, b)    { return a.label.localeCompare(b.label); });
        currencies.sort(function(a, b) { return a.label.localeCompare(b.label); });
        createdBys.sort(function(a, b) { return a.label.localeCompare(b.label); });

        $page.variables.clientOptionsADP.data    = clients;
        $page.variables.currencyOptionsADP.data  = currencies;
        $page.variables.createdByOptionsADP.data = createdBys;

      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load estimations.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadEstimationsChain;
});
