/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadRoleCatalogueChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      // Fetch clients from LOV first — independent of role catalogue so dropdown
      // is always populated even before the OC_ROLE_CATALOGUE table/ORDS exist.
      try {
        var clientsResponse = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovActiveCustomers'
        });
        var clients = [];
        if (clientsResponse.ok) {
          var customerItems = clientsResponse.body.items || [];
          for (var j = 0; j < customerItems.length; j++) {
            var name = customerItems[j].customer_name;
            if (name) { clients.push({ value: name, label: name }); }
          }
          clients.sort(function(a, b) { return a.label.localeCompare(b.label); });
        }
        $page.variables.clientOptionsADP.data = clients;
      } catch (e) {
        // non-fatal — dropdown will remain empty
      }

      try {
        var queryParams = {};
        if ($page.variables.clientId) {
          queryParams.client_id = $page.variables.clientId;
        }

        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/listRoleCatalogue',
          queryParams: queryParams
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = response.body.items || [];

        // Dedup: group by client_name + role_name (case-insensitive)
        var dedupMap = {};
        for (var k = 0; k < items.length; k++) {
          var dk = (items[k].client_name || '').trim().toLowerCase() + '|' +
                   (items[k].role_name   || '').trim().toLowerCase();
          if (!dedupMap[dk]) { dedupMap[dk] = []; }
          dedupMap[dk].push(items[k]);
        }

        var toDelete  = [];
        var cleanItems = [];
        for (var dk in dedupMap) {
          var group = dedupMap[dk];
          if (group.length === 1) {
            cleanItems.push(group[0]);
            continue;
          }
          // Keep: Active first, then lowest role_id
          group.sort(function(a, b) {
            if (a.status === 'Active' && b.status !== 'Active') { return -1; }
            if (b.status === 'Active' && a.status !== 'Active') { return  1; }
            return (a.role_id || 0) - (b.role_id || 0);
          });
          cleanItems.push(group[0]);
          for (var d = 1; d < group.length; d++) { toDelete.push(group[d].role_id); }
        }

        for (var di = 0; di < toDelete.length; di++) {
          try {
            await Actions.callRest(context, {
              endpoint: 'oc_ratecard/deleteRole',
              uriParams: { role_id: toDelete[di] }
            });
          } catch (e) { /* non-fatal */ }
        }

        if (toDelete.length > 0) { items = cleanItems; }

        $page.variables.allRoles      = items;
        $page.variables.rolesADP.data = items;

        var seenRoleNames = {};
        var roleNames = [];

        for (var i = 0; i < items.length; i++) {
          var rn = items[i].role_name;
          if (rn && !seenRoleNames[rn]) { seenRoleNames[rn] = true; roleNames.push({ value: rn, label: rn }); }
        }

        roleNames.sort(function(a, b) { return a.label.localeCompare(b.label); });

        $page.variables.roleNameOptionsADP.data = roleNames;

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
