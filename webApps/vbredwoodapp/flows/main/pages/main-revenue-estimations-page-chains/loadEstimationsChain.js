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

        // Build revenue-model lookups for the New Estimation dialog's dependent
        // dropdowns, from BOTH rate cards and existing estimations so coverage is
        // broad (a client/opportunity counts for a revenue model if either source
        // ties it to that model):
        //   clientModelMap : client_name      -> [revenue_model,...]  (filters Client Name)
        //   oppModelMap    : opportunity_name -> [revenue_model,...]  (tags opportunities)
        var clientModelMap = {};
        var oppModelMap    = {};
        var addModel = function (map, key, model) {
          if (!key || !model) { return; }
          if (!map[key]) { map[key] = []; }
          if (map[key].indexOf(model) === -1) { map[key].push(model); }
        };
        var normName = function (s) {
          return (s !== null && s !== undefined) ? String(s).trim().toLowerCase() : '';
        };

        if (rateCardsResp.ok) {
          (rateCardsResp.body.items || []).forEach(function(rc) {
            addModel(clientModelMap, rc.client_name, rc.revenue_model);
            addModel(oppModelMap, normName(rc.opportunity_name), rc.revenue_model);
          });
        }
        items.forEach(function(e) {
          addModel(clientModelMap, e.client_name, e.revenue_model);
          addModel(oppModelMap, normName(e.opportunity_name), e.revenue_model);
        });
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

          // Tag each opportunity with the revenue models it is associated with
          // (matched by opportunity name against rate cards / estimations) so the
          // dialog can filter opportunities by the selected revenue model.
          opps.forEach(function(o) {
            o.revenue_models = oppModelMap[normName(o.opportunity_name)] || [];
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
