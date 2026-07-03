/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // New Estimation dialog — Revenue Model dropdown (step 3 of the top-down flow:
  // Client -> Opportunity -> Revenue Model).
  //
  // Two cases:
  //   1. The selected CLIENT + OPPORTUNITY already has one or more RATE CARDS.
  //      The model list is restricted to the rate cards' revenue models, and the
  //      rate card drives currency / contract / dates (autofillFromModelChain).
  //      newEst_hasRateCard = true.
  //   2. No rate card exists (a newly typed opportunity, or an existing one with no
  //      rate card yet). Every revenue model is offered and currency / contract /
  //      dates are left open for manual entry. newEst_hasRateCard = false.
  //
  // Triggered when newEst_opportunity changes. Also resolves the canonical
  // opportunity_id for the chosen name, and clears a stale model selection (which in
  // turn clears the auto-filled fields via autofillFromModelChain).
  class filterModelsByOpportunityChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Full set of revenue models — used when no rate card constrains the choice.
      var ALL_MODELS = ['Capacity', 'Labor / T&M', 'Milestone', 'Volume'];

      var client    = $page.variables.newEst_client;
      var opp       = $page.variables.newEst_opportunity;
      var oppMode   = $page.variables.newEst_oppMode;
      var rateCards = $page.variables.rateCardsRaw || [];

      // Distinct revenue models on rate cards for this client + opportunity. Only
      // considered when an EXISTING opportunity is selected (create mode never has a
      // rate card yet).
      var seen = {};
      var rcModels = [];
      if (client && opp && oppMode !== 'create') {
        rateCards.forEach(function(rc) {
          if (rc.client_name !== client || rc.opportunity_name !== opp) { return; }
          var m = rc.revenue_model;
          if (!m || seen[m]) { return; }
          seen[m] = true;
          rcModels.push(m);
        });
        rcModels.sort(function(a, b) { return String(a).localeCompare(String(b)); });
      }

      var hasRateCard = rcModels.length > 0;
      $page.variables.newEst_hasRateCard = hasRateCard;

      var models = hasRateCard ? rcModels : (client && opp ? ALL_MODELS : []);
      $page.variables.revenueModelOptionsForNew.data = models.map(function(m) {
        return { value: m, label: m };
      });

      // Resolve the canonical opportunity_id from the master LOV (opportunity_name is
      // globally unique). createEstimation sends opportunity_id when available and
      // falls back to opportunity_name otherwise. A typed (new) opportunity has none.
      //
      // The selected opportunity is also the authoritative source for the Project
      // Start / End dates (previously taken from the rate card in
      // autofillFromModelChain). Default them here so the dates follow the
      // opportunity regardless of which revenue model / rate card is picked. An
      // opportunity with no captured dates leaves them blank. Changing the
      // opportunity also resets the (start-date-dependent) Transition End Date.
      var toDate = function(v) { return v ? String(v).substring(0, 10) : ''; };
      if (opp && oppMode !== 'create') {
        var masterOpps = ($page.variables.opportunityOptionsForNew
                          && $page.variables.opportunityOptionsForNew.data) || [];
        var match = masterOpps.find(function(o) { return o.opportunity_name === opp; });
        $page.variables.newEst_opportunityId = match ? match.opportunity_id : null;
        $page.variables.newEst_startDate     = match ? toDate(match.opportunity_start_date) : '';
        $page.variables.newEst_endDate       = match ? toDate(match.opportunity_end_date)   : '';
      } else {
        $page.variables.newEst_opportunityId = null;
        $page.variables.newEst_startDate     = '';
        $page.variables.newEst_endDate       = '';
      }
      $page.variables.newEst_transitionEndDate = '';

      // Drop a model selection that is no longer valid. In rate-card mode that means
      // a model not on any rate card; with the full list every model stays valid.
      var selectedModel = $page.variables.newEst_model;
      if (selectedModel && hasRateCard && !seen[selectedModel]) {
        $page.variables.newEst_model = null;
      }
    }
  }

  return filterModelsByOpportunityChain;
});
