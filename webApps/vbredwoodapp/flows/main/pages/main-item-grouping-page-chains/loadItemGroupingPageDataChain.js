/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadItemGroupingPageDataChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        // Fetch in-use grouping IDs first
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getInUseItemGroupingIds'
        });
        if (response.ok) {
          var items = response.body.items || [];
          $page.variables.inUseGroupingIds = items.map(function(r) { return r.id; });
        } else {
          $page.variables.inUseGroupingIds = [];
        }

        // Then fetch groupings
        await Actions.callChain(context, { chain: 'fetchItemGroupingsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load item grouping page data.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadItemGroupingPageDataChain;
});
