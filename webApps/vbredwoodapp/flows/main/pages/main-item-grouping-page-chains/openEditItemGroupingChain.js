/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditItemGroupingChain extends ActionChain {

    async run(context, { groupingId } = {}) {
      const { $page } = context;

      if (!groupingId) return;

      var groupings = $page.variables.allGroupings || [];
      var row = groupings.find(function(g) { return g.grouping_id === groupingId; });
      if (!row) return;

      $page.variables.editingGroupingId = groupingId;
      $page.variables.newGroupingRecord = {
        grouping_name:  row.grouping_name || '',
        description:    row.description || '',
        effective_date: row.effective_date || null
      };
      document.getElementById('addGroupingDialog').open();
    }
  }

  return openEditItemGroupingChain;
});
