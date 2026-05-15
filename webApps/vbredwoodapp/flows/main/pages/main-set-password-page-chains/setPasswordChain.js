/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class setPasswordChain extends ActionChain {
    async run(context) {
      const { $page } = context;

      $page.variables.errorMessage = '';

      var token = ($page.variables.inviteToken || '').trim();
      var password = $page.variables.newPassword || '';
      var confirm = $page.variables.confirmPassword || '';

      if (!token) {
        $page.variables.errorMessage = 'Please enter your invite token.';
        return;
      }

      if (!password || password.length < 6) {
        $page.variables.errorMessage = 'Password must be at least 6 characters.';
        return;
      }

      if (password !== confirm) {
        $page.variables.errorMessage = 'Passwords do not match.';
        return;
      }

      $page.variables.isSubmitting = true;

      try {
        await $page.functions.setPassword(token, password);
        $page.variables.isActivated = true;
      } catch (err) {
        $page.variables.errorMessage = err.message || 'Failed to activate account. Please check your invite token.';
      } finally {
        $page.variables.isSubmitting = false;
      }
    }
  }

  return setPasswordChain;
});
