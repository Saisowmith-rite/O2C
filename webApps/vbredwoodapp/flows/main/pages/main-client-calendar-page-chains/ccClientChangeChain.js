/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class ccClientChangeChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var client = $page.variables.selectedClient;
      var data = ($page.variables.CC_DATA || {})[client];
      var opps = (data && data.opps) || [];

      $page.variables.oppOptionsADP.data = opps.map(function (o) { return { value: o, label: o }; });
      $page.variables.selectedOpp = opps.length ? opps[0] : '';

      await Actions.callChain(context, { chain: 'ccReloadChain' });
    }
  }

  return ccClientChangeChain;
});
