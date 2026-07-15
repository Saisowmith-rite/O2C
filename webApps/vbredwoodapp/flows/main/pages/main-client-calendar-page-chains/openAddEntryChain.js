/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddEntryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.newCalEntry = {
        client: $page.variables.selectedClient || '',
        location: $page.variables.selectedLocation || 'India',
        mode: 'single',
        date: '',
        dateFrom: '',
        dateTo: '',
        weekdays: ['1', '2', '3', '4', '5', '6', '0'],
        workday: 'Yes',
        description: ''
      };
      document.getElementById('calEntryDialog').open();
    }
  }

  return openAddEntryChain;
});
