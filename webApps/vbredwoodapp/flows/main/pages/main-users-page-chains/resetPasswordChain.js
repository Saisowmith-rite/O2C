/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class resetPasswordChain extends ActionChain {

    async run(context, { userId } = {}) {
      const { $page } = context;

      if (!userId) return;

      try {
        var result = await $page.functions.resetPassword(userId);

        var token = result.resetToken || result.reset_token || result.token ||
                    result.password_reset_token || result.passwordResetToken ||
                    result.inviteToken || result.invite_token || result.newToken || '';
        var email = result.email || '';
        /* DEBUG — remove after confirming token field name */
        if (!token) { token = 'API keys: ' + Object.keys(result).join(', '); }

        $page.variables.resetResultToken = token;
        $page.variables.resetResultEmail = email;

        var dlg = document.getElementById('resetResultDialog');
        if (dlg) dlg.open();

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Reset token generated for ' + email + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Reset Failed',
          message: err.message || 'Failed to reset password.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return resetPasswordChain;
});
