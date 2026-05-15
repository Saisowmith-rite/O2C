/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeInviteDialogChain extends ActionChain {
    async run(context) {
      const { $page } = context;

      var dlg = document.getElementById('inviteUserDialog');
      if (dlg) dlg.close();

      // If an invite was just sent, reload the table
      if ($page.variables.lastInviteToken) {
        $page.variables.lastInviteToken = '';
        $page.variables.lastInviteEmail = '';
        var users = await $page.functions.fetchUsers();
        $page.variables.allUsers = users;
        await Actions.callChain(context, { chain: 'applyFiltersChain' });
      }
    }
  }

  return closeInviteDialogChain;
});
