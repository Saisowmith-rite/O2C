/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // Dependent dropdown for the New Estimation dialog:
  // the Opportunity dropdown is driven by the selected Revenue Model and
  // Client Name. An opportunity already carries client_name and is tagged
  // with revenue_model (from its linked rate card) in loadEstimationsChain.
  // Triggered when either newEst_model or newEst_client changes.
  class filterOpportunitiesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var model   = $page.variables.newEst_model;
      var client  = $page.variables.newEst_client;
      // Full, tagged opportunity list (kept intact for the Edit dialog).
      var allOpps = ($page.variables.opportunityOptionsForNew
                     && $page.variables.opportunityOptionsForNew.data) || [];

      // Apply whichever filters are set: client_name and/or revenue_model.
      var filtered = allOpps.filter(function(o) {
        var clientOk = !client || o.client_name   === client;
        var modelOk  = !model  || o.revenue_model === model;
        return clientOk && modelOk;
      });

      $page.variables.opportunityOptionsForNewFiltered.data = filtered;

      // Clear the chosen opportunity only when its own known client/model
      // positively conflicts with the current selection, so an autofill-driven
      // change (opportunity -> client/model) can't clobber a fresh selection.
      var selectedId = $page.variables.newEst_opportunityId;
      if (selectedId !== null && selectedId !== undefined) {
        var selOpp = allOpps.find(function(o) {
          return String(o.opportunity_id) === String(selectedId);
        });
        if (selOpp) {
          var conflicts =
            (model  && selOpp.revenue_model && selOpp.revenue_model !== model) ||
            (client && selOpp.client_name   && selOpp.client_name   !== client);
          if (conflicts) {
            $page.variables.newEst_opportunityId = null;
            $page.variables.newEst_opportunity   = '';
          }
        }
      }
    }
  }

  return filterOpportunitiesChain;
});
