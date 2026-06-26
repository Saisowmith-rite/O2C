/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  /**
   * Dependent dropdown for the New Estimation dialog (top-down flow):
   * when a Client is selected, the Revenue Model dropdown shows only the
   * revenue models that client has a rate card for. The client -> [models]
   * lookup (clientModelMap) is built from rate cards in loadEstimationsChain.
   *
   * Triggered when newEst_client changes. Clears a stale revenue-model
   * selection that isn't valid for the newly chosen client (which in turn
   * cascades to clear the opportunity via filterOpportunitiesChain).
   */
  class filterModelsByClientChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var client   = $page.variables.newEst_client;
      var modelMap = $page.variables.clientModelMap || {};
      var models   = (client && modelMap[client]) ? modelMap[client] : [];

      var options = models.slice().sort(function (a, b) {
        return String(a).localeCompare(String(b));
      }).map(function (m) {
        return { value: m, label: m };
      });

      $page.variables.revenueModelOptionsForNew.data = options;

      // Drop a model selection that isn't valid for the new client.
      var selectedModel = $page.variables.newEst_model;
      if (selectedModel && models.indexOf(selectedModel) === -1) {
        $page.variables.newEst_model = null;
      }
    }
  }

  return filterModelsByClientChain;
});
