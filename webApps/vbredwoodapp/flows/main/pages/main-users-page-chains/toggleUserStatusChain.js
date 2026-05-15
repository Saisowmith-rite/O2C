/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class toggleUserStatusChain extends ActionChain {
    async run(context, { userId, currentStatus } = {}) {
      const { $page } = context;

      if (!userId) return;

      var newStatus = (currentStatus === 'Active') ? 'Inactive' : 'Active';

      try {
        await $page.functions.updateUser(userId, { status: newStatus });

        // Reload table
        var users = await $page.functions.fetchUsers();
        $page.variables.allUsers = users;
        await Actions.callChain(context, { chain: 'applyFiltersChain' });

        await Actions.fireNotificationEvent(context, {
          summary: 'Status Updated',
          message: 'User status changed to ' + newStatus,
          type: 'confirmation',
          displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: err.message || 'Failed to toggle status.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return toggleUserStatusChain;
});
