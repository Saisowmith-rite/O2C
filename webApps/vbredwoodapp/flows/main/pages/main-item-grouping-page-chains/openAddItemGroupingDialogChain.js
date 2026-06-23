/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddItemGroupingDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.editingGroupingId = null;
      $page.variables.newGroupingRecord = { grouping_name: '', description: '', effective_date: null };
      document.getElementById('addGroupingDialog').open();
    }
  }

  return openAddItemGroupingDialogChain;
});
