/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditUserChain extends ActionChain {
    async run(context, { userId } = {}) {
      const { $page } = context;

      if (!userId) return;

      var users = $page.variables.allUsers || [];
      var user = null;
      for (var i = 0; i < users.length; i++) {
        if (users[i].user_id === userId) {
          user = users[i];
          break;
        }
      }

      if (!user) return;

      $page.variables.editingUserId = userId;
      $page.variables.editRecord = {
        full_name: user.full_name,
        email: user.email,
        role: user.role
      };

      var dlg = document.getElementById('editUserDialog');
      if (dlg) dlg.open();
    }
  }

  return openEditUserChain;
});
