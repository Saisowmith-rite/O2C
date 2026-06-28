/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * When the client changes, narrow the opportunity dropdown to that client's
   * opportunities (from the live Opportunity master) and reload the calendar.
   */
  class ccClientChangeChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var client = $page.variables.selectedClient;
      var clientId = ($page.variables.ccClientMap || {})[client];

      var opps = ($page.variables.ccOppList || []).filter(function (o) {
        return Number(o.client_id) === Number(clientId);
      }).map(function (o) {
        return { value: o.opportunity_name, label: o.opportunity_name };
      });

      $page.variables.oppOptionsADP.data = opps;
      $page.variables.dlgOppOptionsADP.data = opps;
      // Clear the opportunity so the user picks from the filtered list (top-down).
      $page.variables.selectedOpp = '';

      await Actions.callChain(context, { chain: 'ccReloadChain' });
    }
  }

  return ccClientChangeChain;
});
