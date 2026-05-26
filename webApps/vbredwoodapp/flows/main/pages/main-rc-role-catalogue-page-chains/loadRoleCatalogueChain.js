/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadRoleCatalogueChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        var queryParams = {};
        if ($page.variables.clientId) {
          queryParams.q = JSON.stringify({ client_id: $page.variables.clientId });
        }

        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/listRoleCatalogue',
          queryParams: queryParams
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = response.body.items || [];
        $page.variables.allRoles      = items;
        $page.variables.rolesADP.data = items;

      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load role catalogue.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadRoleCatalogueChain;
});
