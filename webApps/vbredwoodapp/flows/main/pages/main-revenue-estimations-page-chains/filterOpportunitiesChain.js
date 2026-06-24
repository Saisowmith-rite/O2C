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

      // client_name is always present on an opportunity, so it is the reliable
      // filter. The revenue model link (derived by name from rate cards /
      // estimations) is best-effort, so apply it as a preference, not a hard gate.
      var byClient = allOpps.filter(function(o) {
        return !client || o.client_name === client;
      });
      var byBoth = byClient.filter(function(o) {
        return !model || (o.revenue_models && o.revenue_models.indexOf(model) !== -1);
      });

      // Prefer opportunities that match the selected revenue model; if none of
      // this client's opportunities are tied to that model, fall back to the
      // client's opportunities so a valid opportunity can still be selected.
      var filtered = (model && byBoth.length === 0) ? byClient : byBoth;

      $page.variables.opportunityOptionsForNewFiltered.data = filtered;

      // Clear the chosen opportunity only when its client no longer matches the
      // selected client (the reliable signal). The revenue model is left out of
      // the conflict check so an autofill-driven model change can't clobber a
      // fresh selection.
      var selectedId = $page.variables.newEst_opportunityId;
      if (selectedId !== null && selectedId !== undefined && client) {
        var selOpp = allOpps.find(function(o) {
          return String(o.opportunity_id) === String(selectedId);
        });
        if (selOpp && selOpp.client_name && selOpp.client_name !== client) {
          $page.variables.newEst_opportunityId = null;
          $page.variables.newEst_opportunity   = '';
        }
      }
    }
  }

  return filterOpportunitiesChain;
});
