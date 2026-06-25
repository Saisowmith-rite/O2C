/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadItemsPageDataChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        // 1) In-use item IDs (referenced in rate card lines)
        var inUseResp = await Actions.callRest(context, {
          endpoint: 'oc_masters/getInUseItemIds'
        });
        if (inUseResp.ok) {
          var inUse = inUseResp.body.items || [];
          $page.variables.inUseItemIds = inUse.map(function(r) { return r.id; });
        } else {
          $page.variables.inUseItemIds = [];
        }

        // 2) All units -> name map (for list display; includes tagged/inactive)
        var unitsResp = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCatalogueUnits'
        });
        var unitsMap = {};
        if (unitsResp.ok) {
          (unitsResp.body.items || []).forEach(function(u) { unitsMap[u.unit_id] = u.unit_name; });
        }
        $page.variables.unitsMap = unitsMap;

        // 3) All groupings -> name map + active dropdown options
        var grpResp = await Actions.callRest(context, {
          endpoint: 'oc_masters/getItemGroupings'
        });
        var groupingsMap = {};
        var activeGroupings = [];
        if (grpResp.ok) {
          (grpResp.body.items || []).forEach(function(g) {
            groupingsMap[g.grouping_id] = g.grouping_name;
            if (g.status === 'Active') {
              activeGroupings.push({ grouping_id: g.grouping_id, grouping_name: g.grouping_name, description: g.description });
            }
          });
          activeGroupings.sort(function(a, b) { return (a.grouping_name || '').localeCompare(b.grouping_name || ''); });
        }
        $page.variables.groupingsMap = groupingsMap;
        $page.variables.groupingsLovADP.data = activeGroupings;

        // 4) Assignable units for the Add dialog (none tagged yet, no item context)
        await Actions.callChain(context, { chain: 'fetchAssignableUnitsChain', params: { itemId: null } });

        // 5) Items (enriched with names + in_use)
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
