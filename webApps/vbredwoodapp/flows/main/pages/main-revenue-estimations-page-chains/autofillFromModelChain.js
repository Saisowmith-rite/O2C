/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // New Estimation dialog — runs when the Revenue Model (newEst_model) changes.
  // The Client + Opportunity + Model triple identifies a specific rate card, whose
  // currency / contract are auto-filled here (and the project number is looked up
  // via newEst_autofillTrigger -> onClientSelectedChain). The Project Start / End
  // dates are NOT sourced from the rate card — they default from the opportunity in
  // filterModelsByOpportunityChain. Clearing the model clears the rate-card fields.
  class autofillFromModelChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var client = $page.variables.newEst_client;
      var opp    = $page.variables.newEst_opportunity;
      var model  = $page.variables.newEst_model;

      if (!model) {
        // Model cleared — drop the rate-card-derived fields only. The project dates
        // belong to the opportunity (filterModelsByOpportunityChain), so leave them.
        $page.variables.newEst_rateCardId     = null;
        $page.variables.newEst_currency       = null;
        $page.variables.newEst_contractNumber = '';
        return;
      }

      var rateCards = $page.variables.rateCardsRaw || [];
      // Prefer an Approved rate card; otherwise keep the first match (the list
      // arrives newest-first). A typed (new) opportunity never matches.
      var rc = null;
      if ($page.variables.newEst_oppMode !== 'create') {
        rateCards.forEach(function(c) {
          if (c.client_name !== client || c.opportunity_name !== opp || c.revenue_model !== model) { return; }
          if (!rc || (c.status === 'Approved' && rc.status !== 'Approved')) { rc = c; }
        });
      }
      if (!rc) {
        // No rate card backs this client+opportunity+model — the user fills currency,
        // contract and dates manually. Drop any stale rate-card FK so the estimation
        // is created unlinked (the detail page then prompts to create a rate card).
        $page.variables.newEst_rateCardId = null;
        return;
      }

      $page.variables.newEst_rateCardId = rc.rate_card_id;
      if (rc.currency_code)        { $page.variables.newEst_currency      = rc.currency_code; }
      $page.variables.newEst_contractNumber = rc.contract_number || '';
      // Project Start / End dates intentionally NOT taken from the rate card — they
      // default from the opportunity (filterModelsByOpportunityChain).

      // Look up the project number for this client.
      $page.variables.newEst_autofillTrigger = ($page.variables.newEst_autofillTrigger || 0) + 1;
    }
  }

  return autofillFromModelChain;
});
