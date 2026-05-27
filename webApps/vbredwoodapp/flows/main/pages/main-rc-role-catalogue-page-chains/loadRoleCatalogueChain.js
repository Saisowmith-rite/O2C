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

        var seenRoleNames  = {};
        var seenBandGrades = {};
        var seenCountries  = {};
        var roleNames  = [];
        var bandGrades = [];
        var countries  = [];

        for (var i = 0; i < items.length; i++) {
          var rn = items[i].role_name;
          if (rn && !seenRoleNames[rn])  { seenRoleNames[rn] = true;  roleNames.push({ value: rn, label: rn }); }
          var bg = items[i].band_grade;
          if (bg && !seenBandGrades[bg]) { seenBandGrades[bg] = true; bandGrades.push({ value: bg, label: bg }); }
          var co = items[i].country;
          if (co && !seenCountries[co])  { seenCountries[co] = true;  countries.push({ value: co, label: co }); }
        }

        roleNames.sort(function(a, b)  { return a.label.localeCompare(b.label); });
        bandGrades.sort(function(a, b) { return a.label.localeCompare(b.label); });
        countries.sort(function(a, b)  { return a.label.localeCompare(b.label); });

        $page.variables.roleNameOptionsADP.data  = roleNames;
        $page.variables.bandGradeOptionsADP.data = bandGrades;
        $page.variables.countryOptionsADP.data   = countries;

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
