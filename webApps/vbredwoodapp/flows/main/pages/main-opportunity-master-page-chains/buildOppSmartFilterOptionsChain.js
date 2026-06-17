/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildOppSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var opps = $page.variables.allOpportunities || [];

      var nameSet = {}, clientSet = {}, statusSet = {};
      opps.forEach(function(o) {
        if (o.opportunity_name) nameSet[o.opportunity_name]   = true;
        if (o.client_name)      clientSet[o.client_name]      = true;
        if (o.status)           statusSet[o.status]           = true;
      });

      function toOpts(set) {
        return Object.keys(set).sort().map(function(n) { return { value: n, label: n }; });
      }

      $page.variables.oppNameOptionsADP.data        = toOpts(nameSet);
      $page.variables.clientNameOptionsADP.data     = toOpts(clientSet);
      $page.variables.oppStatusFilterOptionsADP.data = toOpts(statusSet);
    }
  }

  return buildOppSmartFilterOptionsChain;
});
