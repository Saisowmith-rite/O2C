/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class sendInviteChain extends ActionChain {
    async run(context) {
      const { $page } = context;

      var rec = $page.variables.inviteRecord;

      if (!rec.full_name || !rec.email) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Full Name and Email are required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      if (!rec.role) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Please select a role.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      var existing = ($page.variables.allUsers || []).find(function (u) {
        return u.email && u.email.toLowerCase() === rec.email.toLowerCase();
      });
      if (existing) {
        $page.variables.userExistsMsg = rec.email + ' is already registered as ' +
          existing.role + '. Use Edit to change their role.';
        document.getElementById('userExistsDialog').open();
        return;
      }

      try {
        var result = await $page.functions.inviteUser(rec.email, rec.full_name, rec.role);

        // Show the invite result in the dialog
        $page.variables.lastInviteToken = result.inviteToken || result.invite_token || '';
        $page.variables.lastInviteEmail = rec.email;

        await Actions.fireNotificationEvent(context, {
          summary: 'Invite Sent',
          message: 'Email sent to ' + rec.email + '. ' + rec.full_name + ' has been invited as ' + rec.role + '.',
          type: 'confirmation',
          displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to send invite.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return sendInviteChain;
});
