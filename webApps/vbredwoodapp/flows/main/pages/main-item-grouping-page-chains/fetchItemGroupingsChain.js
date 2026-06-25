/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchItemGroupingsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getItemGroupings'
        });

        if (response.ok) {
          var groupings = response.body.items || [];
          var inUseIds = $page.variables.inUseGroupingIds || [];

          // Enrich with in_use flag
          groupings.forEach(function(g) {
            g.in_use = inUseIds.indexOf(g.grouping_id) !== -1;
          });

          // Sort by created_on ascending
          groupings.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });

          $page.variables.allGroupings = groupings;
          $page.variables.groupingsADP.data = groupings;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch item groupings: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load item groupings.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return fetchItemGroupingsChain;
});
