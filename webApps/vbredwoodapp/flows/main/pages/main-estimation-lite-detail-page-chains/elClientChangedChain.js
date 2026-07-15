/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Client → narrow the Opportunity list to that client's opportunities. */
  class elClientChangedChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      var client = $page.variables.el_client;
      var opps = ($page.variables.elAllOpps || []).filter(function (o) {
        return (o.client_name || '') === client;
      });
      var seen = {}, opts = [];
      opps.forEach(function (o) {
        var nm = o.opportunity_name;
        if (nm && !seen[nm]) { seen[nm] = true; opts.push({ value: nm, label: nm }); }
      });
      opts.sort(function (a, b) { return a.label.localeCompare(b.label); });
      $page.variables.elOppOptionsADP.data = opts;

      // Reset downstream selections (skip when an edit-load is pre-seeding el_opp).
      if ($page.variables.el_opp && !opts.some(function (o) { return o.value === $page.variables.el_opp; })) {
        $page.variables.el_opp = '';
      }
    }
  }
  return elClientChangedChain;
});
