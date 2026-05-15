/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadUnitsPageDataChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        // Fetch in-use unit IDs first
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getInUseUnitIds'
        });
        if (response.ok) {
          var items = response.body.items || [];
          $page.variables.inUseUnitIds = items.map(function(r) { return r.id; });
        } else {
          $page.variables.inUseUnitIds = [];
        }

        // Then fetch units
        await Actions.callChain(context, { chain: 'fetchUnitsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load units page data.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadUnitsPageDataChain;
});
