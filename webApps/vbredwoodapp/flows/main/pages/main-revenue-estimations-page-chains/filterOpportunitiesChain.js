/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // New Estimation dialog — Opportunity dropdown (step 2 of the top-down flow:
  // Client -> Opportunity -> Revenue Model). Opportunities are sourced from the
  // MASTER opportunity list (oc_lov/lovOpportunities), filtered to the selected
  // CLIENT. One option per opportunity_name; nothing is shown until a client is
  // chosen. The user may also switch to "+ Create new opportunity" mode and type a
  // new name (handled in createEstimationChain).
  //
  // Triggered when newEst_client changes (and once on load).
  class filterOpportunitiesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var client     = $page.variables.newEst_client;
      var masterOpps = ($page.variables.opportunityOptionsForNew
                        && $page.variables.opportunityOptionsForNew.data) || [];

      // Distinct opportunity_names for this client from the master list. With no
      // client selected the list is empty (the Opportunity field is disabled until a
      // client is picked).
      var seen = {};
      var options = [];
      if (client) {
        masterOpps.forEach(function(o) {
          if (o.client_name !== client) { return; }
          var name = o.opportunity_name;
          if (!name || seen[name]) { return; }
          seen[name] = true;
          options.push({
            opportunity_name: name,
            client_name:      o.client_name,
            opportunity_id:   o.opportunity_id
          });
        });
        options.sort(function(a, b) { return a.opportunity_name.localeCompare(b.opportunity_name); });
      }

      $page.variables.opportunityOptionsForNewFiltered.data = options;

      // A client change always resets the Opportunity selection (back to select
      // mode), which cascades to the Revenue Model list and the auto-filled fields
      // via filterModelsByOpportunityChain. On initial load there is no selection,
      // so this is a no-op.
      $page.variables.newEst_oppMode = 'select';
      if ($page.variables.newEst_opportunity) {
        $page.variables.newEst_opportunity   = '';
        $page.variables.newEst_opportunityId = null;
      }
    }
  }

  return filterOpportunitiesChain;
});
