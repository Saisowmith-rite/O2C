/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddGroupDialogChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      $page.variables.editingGroupId = null;
      $page.variables.newGroupRecord = { group_name: '' };
      $page.variables.saveGroupError = '';
      document.getElementById('addGroupDialog').open();
    }
  }

  return openAddGroupDialogChain;
});
