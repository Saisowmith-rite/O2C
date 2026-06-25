/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildProjFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var projects = $page.variables.allProjects || [];

      var clientSet = {}, modelSet = {}, currencySet = {};
      projects.forEach(function (p) {
        if (p.client)        clientSet[p.client] = true;
        if (p.revenue_model) modelSet[p.revenue_model] = true;
        if (p.currency)      currencySet[p.currency] = true;
      });

      function toOpts(set) {
        return Object.keys(set).sort().map(function (n) { return { value: n, label: n }; });
      }

      $page.variables.clientFilterOptADP.data = toOpts(clientSet);
      $page.variables.modelFilterOptADP.data = toOpts(modelSet);
      $page.variables.currencyFilterOptADP.data = toOpts(currencySet);
    }
  }

  return buildProjFilterOptionsChain;
});
