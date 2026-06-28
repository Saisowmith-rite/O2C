/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddEntryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.newCalEntry = {
        client: $page.variables.selectedClient || '',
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
