/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddEntryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var client = $page.variables.selectedClient || 'Rite Digital';
      var d = ($page.variables.CC_DATA || {})[client];
      var opps = (d && d.opps) || [];
      $page.variables.dlgOppOptionsADP.data = opps.map(function (o) { return { value: o, label: o }; });
      $page.variables.newCalEntry = {
        client: client,
        opp: $page.variables.selectedOpp || opps[0] || '',
        location: $page.variables.selectedLocation || 'India',
        date: '',
        workday: 'Yes'
      };
      document.getElementById('calEntryDialog').open();
    }
  }

  return openAddEntryChain;
});
