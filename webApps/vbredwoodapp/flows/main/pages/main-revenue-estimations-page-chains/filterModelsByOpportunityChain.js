/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // New Estimation dialog — Revenue Model dropdown (step 3 of the top-down flow:
  // Client -> Opportunity -> Revenue Model). The model list is the distinct revenue
  // models that exist on RATE CARDS for the selected CLIENT + OPPORTUNITY. A single
  // opportunity can carry several rate cards with different models, which is why the
  // model can only be chosen after the opportunity.
  //
  // Triggered when newEst_opportunity changes. Also resolves the canonical
  // opportunity_id for the chosen name, and clears a stale model selection (which in
  // turn clears the auto-filled fields via autofillFromModelChain).
  class filterModelsByOpportunityChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var client    = $page.variables.newEst_client;
      var opp       = $page.variables.newEst_opportunity;
      var rateCards = $page.variables.rateCardsRaw || [];

      // Distinct revenue models for this client + opportunity (empty until both set).
      var seen = {};
      var models = [];
      if (client && opp) {
        rateCards.forEach(function(rc) {
          if (rc.client_name !== client || rc.opportunity_name !== opp) { return; }
          var m = rc.revenue_model;
          if (!m || seen[m]) { return; }
          seen[m] = true;
          models.push(m);
        });
        models.sort(function(a, b) { return String(a).localeCompare(String(b)); });
      }

      $page.variables.revenueModelOptionsForNew.data = models.map(function(m) {
        return { value: m, label: m };
      });

      // Resolve the canonical opportunity_id from the master LOV (opportunity_name is
      // globally unique). createEstimation sends opportunity_id when available and
      // falls back to opportunity_name otherwise.
      if (opp) {
        var masterOpps = ($page.variables.opportunityOptionsForNew
                          && $page.variables.opportunityOptionsForNew.data) || [];
        var match = masterOpps.find(function(o) { return o.opportunity_name === opp; });
        $page.variables.newEst_opportunityId = match ? match.opportunity_id : null;
      } else {
        $page.variables.newEst_opportunityId = null;
      }

      // Drop a model selection that isn't valid for the new opportunity.
      var selectedModel = $page.variables.newEst_model;
      if (selectedModel && !seen[selectedModel]) {
        $page.variables.newEst_model = null;
      }
    }
  }

  return filterModelsByOpportunityChain;
});
