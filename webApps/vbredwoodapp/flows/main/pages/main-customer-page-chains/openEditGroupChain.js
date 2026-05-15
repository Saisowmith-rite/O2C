/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditGroupChain extends ActionChain {

    async run(context, { groupId } = {}) {
      const { $page } = context;

      if (!groupId) return;

      var groups = $page.variables.allCustomerGroups || [];
      var row = groups.find(function(g) { return g.group_id === groupId; });
      if (!row) return;

      // Capture old values for audit comparison on save
      $page.variables.auditOldRecord = {
        entity_type: 'Group',
        entity_id:   row.group_id,
        entity_name: row.group_name,
        old_value:   'Name: ' + row.group_name
      };

      $page.variables.editingGroupId = groupId;
      $page.variables.newGroupRecord = { group_name: row.group_name };
      document.getElementById('addGroupDialog').open();
    }
  }

  return openEditGroupChain;
});
