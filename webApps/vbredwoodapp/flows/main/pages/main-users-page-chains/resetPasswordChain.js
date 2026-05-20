/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class resetPasswordChain extends ActionChain {

    async run(context, { userId } = {}) {
      const { $page } = context;

      if (!userId) return;

      try {
        await $page.functions.resetPassword(userId);

        await Actions.fireNotificationEvent(context, {
          summary: 'Password Reset',
          message: 'Password reset email has been sent to the user.',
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
