/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // Dependent dropdown for the New Estimation dialog:
  // the Opportunity dropdown is driven by the selected Revenue Model and
  // Client Name. Each opportunity carries client_name and is tagged with
  // revenue_models (the models it is tied to via rate cards / estimations) in
  // loadEstimationsChain. Triggered when either newEst_model or newEst_client
  // changes.
  class filterOpportunitiesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var model   = $page.variables.newEst_model;
      var client  = $page.variables.newEst_client;
      // Full, tagged opportunity list (kept intact for the Edit dialog).
      var allOpps = ($page.variables.opportunityOptionsForNew
                     && $page.variables.opportunityOptionsForNew.data) || [];

      // Apply whichever filters are set: client_name and/or revenue model.
      var filtered = allOpps.filter(function(o) {
        var clientOk = !client || o.client_name === client;
        var modelOk  = !model  || (o.revenue_models && o.revenue_models.indexOf(model) !== -1);
        return clientOk && modelOk;
      });

      $page.variables.opportunityOptionsForNewFiltered.data = filtered;

      // Clear the chosen opportunity only when its own known client/models
      // positively conflict with the current selection, so an autofill-driven
      // change (opportunity -> client/model) can't clobber a fresh selection.
      var selectedId = $page.variables.newEst_opportunityId;
      if (selectedId !== null && selectedId !== undefined) {
        var selOpp = allOpps.find(function(o) {
          return String(o.opportunity_id) === String(selectedId);
        });
        if (selOpp) {
          var modelConflict  = model && selOpp.revenue_models && selOpp.revenue_models.length > 0 &&
                               selOpp.revenue_models.indexOf(model) === -1;
          var clientConflict = client && selOpp.client_name && selOpp.client_name !== client;
          if (modelConflict || clientConflict) {
            $page.variables.newEst_opportunityId = null;
            $page.variables.newEst_opportunity   = '';
          }
        }
      }
    }
  }

  return filterOpportunitiesChain;
});
