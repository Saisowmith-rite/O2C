/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadItemsPageDataChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        // Fetch in-use item IDs first
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getInUseItemIds'
        });
        if (response.ok) {
          var items = response.body.items || [];
          $page.variables.inUseItemIds = items.map(function(r) { return r.id; });
        } else {
          $page.variables.inUseItemIds = [];
        }

        // Then fetch items
        await Actions.callChain(context, { chain: 'fetchItemsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load items page data.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadItemsPageDataChain;
});
