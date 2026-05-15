/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddItemDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.editingItemId = null;
      $page.variables.newItemRecord = { item_name: '', description: '' };
      document.getElementById('addItemDialog').open();
    }
  }

  return openAddItemDialogChain;
});
