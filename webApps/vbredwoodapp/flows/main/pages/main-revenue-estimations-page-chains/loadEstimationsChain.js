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
          Actions.callRest(context, { endpoint: 'oc_masters/listOpportunities' }),
          Actions.callRest(context, { endpoint: 'oc_ratecard/listRateCards' })
        ]);

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        // Show only the latest version of each estimation. Superseded versions
        // (is_latest='N') are historical snapshots reachable via the detail page's
        // Version History — they must not clutter the main list. Rows with no
        // is_latest flag (legacy/pre-versioning data) are treated as latest.
        var items = (response.body.items || []).filter(function (e) {
          return e.is_latest === undefined || e.is_latest === null || e.is_latest === 'Y';
        });

        $page.variables.allEstimations      = items;
        $page.variables.estimationsADP.data = items;

        // Keep the raw rate cards — they carry the authoritative
        // (client_name, opportunity_name, revenue_model, rate_card_id, currency,
        // dates) tuples used to build the New Estimation dialog's Opportunity
        // dropdown (see filterOpportunitiesChain).
        var rateCards = rateCardsResp.ok ? (rateCardsResp.body.items || []) : [];
        $page.variables.rateCardsRaw = rateCards;

        // Master customers — the authoritative client list. Loaded first so the
        // New Estimation Client dropdown can be built from EVERY active customer
        // (not just those that happen to have a rate card). masterCustomersRaw is
        // also used to resolve a client_name to its customer_id (project-number
        // lookup in onClientSelectedChain, opportunity creation in
        // createEstimationChain).
        if (clientsResp.ok) {
          $page.variables.masterCustomersRaw = clientsResp.body.items || [];
        }

        // New Estimation dialog — the Client dropdown is sourced from the MASTER
        // customer list so every active client is selectable, regardless of whether
        // a rate card exists yet. (Opportunity, Revenue Model and the rate-card
        // auto-fill still derive from rateCardsRaw downstream.)
        var seenClient = {};
        var clientOpts = [];
        ($page.variables.masterCustomersRaw || []).forEach(function(c) {
          var name = c.customer_name;
          if (!name || seenClient[name]) { return; }
          seenClient[name] = true;
          clientOpts.push({ value: name, label: name });
        });
        clientOpts.sort(function(a, b) { return a.label.localeCompare(b.label); });
        $page.variables.clientOptionsForNew.data = clientOpts;

        if (oppsResp.ok) {
          // Master opportunity list — used by the Edit dialog, to resolve a rate
          // card's opportunity_name back to its canonical opportunity_id, and to
          // default the New Estimation Project Start / End dates from the selected
          // opportunity (filterModelsByOpportunityChain).
          //
          // Sourced from oc_masters/listOpportunities (NOT oc_lov/lovOpportunities):
          // the master feed is the one that carries the opportunity's own
          // start / end dates. It returns client_id (client_name may be absent), so
          // resolve client_name from the master customer list, and exclude
          // Cancelled / Lost to match the LOV's active-only behaviour.
          var custNameById = {};
          ($page.variables.masterCustomersRaw || []).forEach(function(c) {
            custNameById[c.customer_id] = c.customer_name;
          });
          var masterOpps = (oppsResp.body.items || [])
            .filter(function(o) { return o.status !== 'Cancelled' && o.status !== 'Lost'; })
            .map(function(o) {
              return Object.assign({}, o, {
                client_name: o.client_name || custNameById[o.client_id] || ''
              });
            });
          $page.variables.opportunityOptionsForNew.data = masterOpps;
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
