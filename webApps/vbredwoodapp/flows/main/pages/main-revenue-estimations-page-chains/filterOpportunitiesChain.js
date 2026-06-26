/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // New Estimation dialog — Opportunity dropdown (step 2 of the top-down flow:
  // Client -> Opportunity -> Revenue Model). Opportunities are sourced from RATE
  // CARDS (the authoritative client <-> opportunity link), filtered by the selected
  // CLIENT only. One option per opportunity_name; nothing is shown until a client is
  // chosen. Opportunity is select-only here (no inline creation).
  //
  // Triggered when newEst_client changes (and once on load).
  class filterOpportunitiesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var client    = $page.variables.newEst_client;
      var rateCards = $page.variables.rateCardsRaw || [];

      // Distinct opportunity_names for this client. With no client selected the list
      // is empty (the Opportunity field is disabled until a client is picked).
      var seen = {};
      var options = [];
      if (client) {
        rateCards.forEach(function(rc) {
          if (rc.client_name !== client) { return; }
          var name = rc.opportunity_name;
          if (!name || seen[name]) { return; }
          seen[name] = true;
          options.push({ opportunity_name: name, client_name: rc.client_name });
        });
        options.sort(function(a, b) { return a.opportunity_name.localeCompare(b.opportunity_name); });
      }

      $page.variables.opportunityOptionsForNewFiltered.data = options;

      // A client change always resets the Opportunity selection, which cascades to
      // the Revenue Model list and the auto-filled fields via
      // filterModelsByOpportunityChain. This keeps the Revenue Model list matched to
      // the current client (the same opportunity_name can be valid for more than one
      // client). On initial load there is no selection, so this is a no-op.
      if ($page.variables.newEst_opportunity) {
        $page.variables.newEst_opportunity   = '';
        $page.variables.newEst_opportunityId = null;
      }
    }
  }

  return filterOpportunitiesChain;
});
