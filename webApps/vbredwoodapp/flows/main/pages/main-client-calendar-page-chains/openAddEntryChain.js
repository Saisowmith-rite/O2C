/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddEntryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var client = $page.variables.selectedClient || '';
      var cid = ($page.variables.ccClientMap || {})[client];
      var opps = ($page.variables.ccOppList || []).filter(function (o) {
        return Number(o.client_id) === Number(cid);
      }).map(function (o) {
        return { value: o.opportunity_name, label: o.opportunity_name };
      });
      $page.variables.dlgOppOptionsADP.data = opps;
      $page.variables.newCalEntry = {
        client: client,
        opp: opps.length ? opps[0].value : '',
        location: $page.variables.selectedLocation || 'India',
        date: '',
        workday: 'Yes',
        description: ''
      };
      document.getElementById('calEntryDialog').open();
    }
  }

  return openAddEntryChain;
});
