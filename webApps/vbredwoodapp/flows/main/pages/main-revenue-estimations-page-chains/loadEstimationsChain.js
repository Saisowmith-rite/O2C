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

        // From the rate cards build two lookups used by the New Estimation dialog:
        //   clientModelMap : client_name -> [revenue_model,...]  (filters Client Name)
        //   rcModelById    : rate_card_id -> revenue_model       (tags each opportunity)
        var clientModelMap = {};
        var rcModelById    = {};
        if (rateCardsResp.ok) {
          (rateCardsResp.body.items || []).forEach(function(rc) {
            var name  = rc.client_name;
            var model = rc.revenue_model;
            if (rc.rate_card_id !== null && rc.rate_card_id !== undefined) {
              rcModelById[String(rc.rate_card_id)] = model || null;
            }
            if (!name || !model) { return; }
            if (!clientModelMap[name]) { clientModelMap[name] = []; }
            if (clientModelMap[name].indexOf(model) === -1) { clientModelMap[name].push(model); }
          });
        }
        $page.variables.clientModelMap = clientModelMap;

        // Populate New Estimation dialog dropdowns from master data
        if (clientsResp.ok) {
          var rawCustomers = clientsResp.body.items || [];
          $page.variables.masterCustomersRaw = rawCustomers;
          var masterClients = rawCustomers.map(function(c) {
            return { value: c.customer_name, label: c.customer_name };
          });
          masterClients.sort(function(a, b) { return a.label.localeCompare(b.label); });
          // Full client list (source of truth) + the displayed list, which
          // filterClientsByModelChain narrows when a revenue model is selected.
          $page.variables.clientOptionsAllRaw      = masterClients;
          $page.variables.clientOptionsForNew.data = masterClients;
        }

        if (oppsResp.ok) {
          var opps = oppsResp.body.items || [];

          // Tag each opportunity with the revenue model of its linked rate card
          // so the dialog can filter opportunities by the selected revenue model.
          opps.forEach(function(o) {
            o.revenue_model = (o.rate_card_id !== null && o.rate_card_id !== undefined)
              ? (rcModelById[String(o.rate_card_id)] || null)
              : null;
          });

          // Full list (used by the Edit dialog and as the source for the New
          // dialog filter) + the New dialog's displayed list, which
          // filterOpportunitiesChain narrows by client + revenue model.
          $page.variables.opportunityOptionsForNew.data         = opps;
          $page.variables.opportunityOptionsForNewFiltered.data = opps;
        }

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
