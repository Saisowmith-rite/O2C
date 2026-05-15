/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditItemChain extends ActionChain {

    async run(context, { itemId } = {}) {
      const { $page } = context;

      if (!itemId) return;

      var items = $page.variables.allItems || [];
      var row = items.find(function(i) { return i.item_id === itemId; });
      if (!row) return;

      $page.variables.editingItemId = itemId;
      $page.variables.newItemRecord = {
        item_name:      row.item_name || '',
        description:    row.description || '',
        effective_date: row.effective_date || null
      };
      document.getElementById('addItemDialog').open();
    }
  }

  return openEditItemChain;
});
