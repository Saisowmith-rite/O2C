/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCorpRolesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_corp_master/listCorpRoles'
        });

        if (response.ok) {
          var roles = response.body.items || [];
          roles.sort(function(a, b) {
            return (a.role_name || '').localeCompare(b.role_name || '');
          });

          $page.variables.allCorpRoles = roles;
          $page.variables.corpRolesADP.data = roles;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch corporate roles: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load corporate roles.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return fetchCorpRolesChain;
});
