/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class ccToggleWorkdayChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var d = $page.variables.pendingToggleDate;
      if (!d) return;
      var client = $page.variables.selectedClient;
      var loc = $page.variables.selectedLocation;
      var arr = ((($page.variables.CC_DATA || {})[client] || {}).locations || {})[loc] || [];
      var hit = arr.find(function (r) { return r.date === d; });
      if (hit) {
        hit.work = !hit.work;
        if (hit.work) hit.desc = 'Working Day';
        else if (hit.desc === 'Working Day') hit.desc = 'Holiday';
      }
      $page.variables.pendingToggleDate = '';
      await Actions.callChain(context, { chain: 'ccReloadChain' });
    }
  }

  return ccToggleWorkdayChain;
});
