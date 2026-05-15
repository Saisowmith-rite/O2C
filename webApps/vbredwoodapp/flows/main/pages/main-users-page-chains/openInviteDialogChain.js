/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openInviteDialogChain extends ActionChain {
    async run(context) {
      const { $page } = context;

      $page.variables.inviteRecord = { full_name: '', email: '', role: 'PM' };
      $page.variables.lastInviteToken = '';
      $page.variables.lastInviteEmail = '';

      var dlg = document.getElementById('inviteUserDialog');
      if (dlg) dlg.open();
    }
  }

  return openInviteDialogChain;
});
