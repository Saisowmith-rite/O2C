/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchItemsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCatalogueItems'
        });

        if (response.ok) {
          var items = response.body.items || [];
          var inUseIds = $page.variables.inUseItemIds || [];
          var unitsMap = $page.variables.unitsMap || {};
          var groupingsMap = $page.variables.groupingsMap || {};

          // Enrich with in_use flag + resolved grouping/unit names
          items.forEach(function(item) {
            item.in_use = inUseIds.indexOf(item.item_id) !== -1;
            item.grouping_name = (item.item_grouping_id != null ? groupingsMap[item.item_grouping_id] : '') || '';
            item.unit_name = (item.unit_id != null ? unitsMap[item.unit_id] : '') || '';
          });

          // Sort by created_on ascending
          items.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });

          $page.variables.allItems = items;
          $page.variables.itemsADP.data = items;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch items: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load items.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return fetchItemsChain;
});
