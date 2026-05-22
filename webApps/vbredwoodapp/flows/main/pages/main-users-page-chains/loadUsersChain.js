/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadUsersChain extends ActionChain {
    async run(context) {
      const { $page, $application } = context;

      // Only Admin can access this page
      if ($application.variables.currentRole !== 'Admin') {
        await Actions.fireNotificationEvent(context, {
          summary: 'Access Denied',
          message: 'Only administrators can manage users.',
          type: 'error',
          displayMode: 'transient'
        });
        await Actions.navigateToPage(context, { page: 'main-start' });
        return;
      }

      $page.variables.isFetching = true;
      try {
        var users = await $page.functions.fetchUsers();
        $page.variables.allUsers = users;
        $page.variables.usersADP.data = users;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: 'Failed to load users: ' + err.message,
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
        $page.functions.fixOverviewPageSpacing();
        $page.functions.fixSmartSearchPlaceholder('Search Users...');
      }
    }
  }

  return loadUsersChain;
});
