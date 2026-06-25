/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  // Dependent dropdown for the New Estimation dialog:
  // when a Revenue Model is selected, the Client Name dropdown shows only
  // clients that have a rate card using that revenue model (e.g. picking
  // "Volume" lists only Volume clients). The client -> models lookup is built
  // in loadEstimationsChain from the rate cards.
  class filterClientsByModelChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var model      = $page.variables.newEst_model;
      var allClients = $page.variables.clientOptionsAllRaw || [];
      var modelMap   = $page.variables.clientModelMap || {};

      var filtered;
      if (!model) {
        // No revenue model chosen yet — show every client.
        filtered = allClients.slice();
      } else {
        filtered = allClients.filter(function(c) {
          var models = modelMap[c.value];
          return models && models.indexOf(model) !== -1;
        });
      }

      $page.variables.clientOptionsForNew.data = filtered;

      // If a model is selected and the already-chosen client is not tied to it,
      // clear the stale selection so the dropdown can't display a client that
      // isn't valid for the chosen revenue model.
      var selectedClient = $page.variables.newEst_client;
      if (model && selectedClient) {
        var selModels = modelMap[selectedClient];
        if (!selModels || selModels.indexOf(model) === -1) {
          $page.variables.newEst_client = '';
          // Project Number was looked up for the now-cleared client, so clear it
          // too. (The rate-card fields clear in filterOpportunitiesChain.)
          $page.variables.newEst_projectNumber = '';
        }
      }
    }
  }

  return filterClientsByModelChain;
});
