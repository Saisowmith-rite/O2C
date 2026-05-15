/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class resendInviteChain extends ActionChain {
    async run(context, { userId } = {}) {
      const { $page } = context;

      if (!userId) return;

      try {
        var result = await $page.functions.resendInvite(userId);

        var token = result.inviteToken || result.invite_token || '';
        var email = result.email || '';

        // Open the invite dialog to show the new token
        $page.variables.inviteRecord = { full_name: '', email: '', role: '' };
        $page.variables.lastInviteToken = token;
        $page.variables.lastInviteEmail = email;

        var dlg = document.getElementById('inviteUserDialog');
        if (dlg) dlg.open();

        await Actions.fireNotificationEvent(context, {
          summary: 'Invite Resent',
          message: 'New invite email sent to ' + email + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to resend invite.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return resendInviteChain;
});
