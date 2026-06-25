/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildAccrualFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rows = $page.variables.allAccruals || [];

      var clientSet = {}, modelSet = {}, statusSet = {}, currencySet = {};
      rows.forEach(function (r) {
        if (r.client)   clientSet[r.client] = true;
        if (r.model)    modelSet[r.model] = true;
        if (r.status)   statusSet[r.status] = true;
        if (r.currency) currencySet[r.currency] = true;
      });

      function toOpts(set) {
        return Object.keys(set).sort().map(function (n) { return { value: n, label: n }; });
      }

      $page.variables.clientFilterOptADP.data = toOpts(clientSet);
      $page.variables.modelFilterOptADP.data = toOpts(modelSet);
      $page.variables.statusFilterOptADP.data = toOpts(statusSet);
      $page.variables.currencyFilterOptADP.data = toOpts(currencySet);
    }
  }

  return buildAccrualFilterOptionsChain;
});
