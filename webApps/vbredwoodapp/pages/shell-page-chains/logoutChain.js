/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var BASE_URL = 'https://ords-sit.rite.digital/ords/cleanserite';

  class logoutChain extends ActionChain {

    async run(context) {
      const { $application } = context;

      var token = $application.variables.sessionToken;

      // Call server to invalidate session (fire-and-forget)
      if (token) {
        try {
          fetch(BASE_URL + '/oc/auth/logout', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            body: JSON.stringify({ token: token })
          });
        } catch (e) {}
      }

      // Clear app variables
      $application.variables.isLoggedIn = false;
      $application.variables.sessionToken = '';
      $application.variables.currentUserId = null;
      $application.variables.currentEmail = '';
      $application.variables.currentRole = '';
      $application.variables.userName = '';
      $application.variables.activeNav = 'main-start';

      // Clear localStorage
      try {
        localStorage.removeItem('oc_session_token');
        localStorage.removeItem('oc_user_name');
        localStorage.removeItem('oc_user_email');
        localStorage.removeItem('oc_user_role');
        localStorage.removeItem('oc_user_id');
      } catch (e) {}

      // Navigate to login (use navigateToFlow since main-login lives inside the 'main' flow)
      await Actions.navigateToFlow(context, { flow: 'main', page: 'main-login' });
    }
  }

  return logoutChain;
});
