/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // Dependent dropdown for the New Estimation dialog.
  // The Opportunity options are sourced from RATE CARDS (not the opportunity
  // master), because a rate card carries the authoritative
  // (client_name, opportunity_name, revenue_model, rate_card_id, currency, dates)
  // tuple. Opportunity names are reused across clients via rate cards, so
  // filtering the master by client misses valid matches — the rate card is the
  // real link between a client + revenue model and an opportunity.
  //
  // Triggered when newEst_model or newEst_client changes (and once on load).
  class filterOpportunitiesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var model     = $page.variables.newEst_model;
      var client    = $page.variables.newEst_client;
      var rateCards = $page.variables.rateCardsRaw || [];

      // opportunity_name is globally unique in the master, so it maps to a
      // single canonical opportunity_id (used by createEstimation when present).
      var masterOpps = ($page.variables.opportunityOptionsForNew
                        && $page.variables.opportunityOptionsForNew.data) || [];
      var oppIdByName = {};
      masterOpps.forEach(function(o) {
        if (o.opportunity_name) { oppIdByName[o.opportunity_name] = o.opportunity_id; }
      });

      // Rate cards matching the selected client and/or revenue model.
      var matches = rateCards.filter(function(rc) {
        var clientOk = !client || rc.client_name   === client;
        var modelOk  = !model  || rc.revenue_model === model;
        return clientOk && modelOk;
      });

      // One option per opportunity_name; prefer an Approved rate card, otherwise
      // keep the first seen (the list arrives newest-first).
      var byName = {};
      matches.forEach(function(rc) {
        var key  = rc.opportunity_name;
        if (!key) { return; }
        var prev = byName[key];
        if (!prev || (rc.status === 'Approved' && prev.status !== 'Approved')) {
          byName[key] = rc;
        }
      });

      var toDate = function(v) { return v ? String(v).substring(0, 10) : ''; };
      var options = Object.keys(byName).map(function(name) {
        var rc = byName[name];
        return {
          rate_card_id:         rc.rate_card_id,
          opportunity_id:       (oppIdByName[name] !== undefined ? oppIdByName[name] : null),
          opportunity_name:     name,
          client_name:          rc.client_name,
          revenue_model:        rc.revenue_model,
          currency_code:        rc.currency_code || null,
          contract_number:      rc.contract_number || '',
          effective_start_date: toDate(rc.effective_start_date),
          effective_end_date:   toDate(rc.effective_end_date)
        };
      });
      options.sort(function(a, b) { return a.opportunity_name.localeCompare(b.opportunity_name); });

      $page.variables.opportunityOptionsForNewFiltered.data = options;

      // Drop a stale selection if the chosen rate card is no longer in the list.
      var selectedRcId = $page.variables.newEst_oppRcId;
      if (selectedRcId !== null && selectedRcId !== undefined) {
        var stillThere = options.some(function(o) {
          return String(o.rate_card_id) === String(selectedRcId);
        });
        if (!stillThere) {
          $page.variables.newEst_oppRcId       = null;
          $page.variables.newEst_opportunityId = null;
          $page.variables.newEst_opportunity   = '';
          // The chosen opportunity is no longer valid (e.g. the revenue model or
          // client changed), so clear the fields that were auto-filled from its
          // rate card. (Duration recalculates from the cleared dates.)
          $page.variables.newEst_rateCardId        = null;
          $page.variables.newEst_currency          = null;
          $page.variables.newEst_contractNumber    = '';
          $page.variables.newEst_startDate         = '';
          $page.variables.newEst_endDate           = '';
          $page.variables.newEst_transitionEndDate = '';
          $page.variables.newEst_durationMonths    = '';
        }
      }
    }
  }

  return filterOpportunitiesChain;
});
