/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildCorpRateSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rates = $page.variables.allCorpRates || [];

      var roleSet = {}, countrySet = {};
      rates.forEach(function(r) {
        if (r.role_name)    roleSet[r.role_name]       = true;
        if (r.country_name) countrySet[r.country_name] = true;
      });

      $page.variables.roleNameOptionsADP.data    = Object.keys(roleSet).sort().map(function(n) { return { value: n, label: n }; });
      $page.variables.countryNameOptionsADP.data = Object.keys(countrySet).sort().map(function(n) { return { value: n, label: n }; });
    }
  }

  return buildCorpRateSmartFilterOptionsChain;
});
