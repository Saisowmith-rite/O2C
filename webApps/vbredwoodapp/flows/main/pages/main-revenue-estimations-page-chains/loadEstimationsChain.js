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

        // New Estimation dialog — the Client dropdown is sourced from RATE CARDS (the
        // same source as Opportunity and Revenue Model). This way every client shown
        // has at least one rate card -> at least one opportunity and model, so the
        // top-down cascade (Client -> Opportunity -> Revenue Model) never dead-ends.
        var seenRcClient = {};
        var rcClients = [];
        rateCards.forEach(function(rc) {
          var name = rc.client_name;
          if (!name || seenRcClient[name]) { return; }
          seenRcClient[name] = true;
          rcClients.push({ value: name, label: name });
        });
        rcClients.sort(function(a, b) { return a.label.localeCompare(b.label); });
        $page.variables.clientOptionsForNew.data = rcClients;

        // Master customers are still loaded — used to resolve a client_name to its
        // customer_id for the project-number lookup (onClientSelectedChain).
        if (clientsResp.ok) {
          $page.variables.masterCustomersRaw = clientsResp.body.items || [];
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
