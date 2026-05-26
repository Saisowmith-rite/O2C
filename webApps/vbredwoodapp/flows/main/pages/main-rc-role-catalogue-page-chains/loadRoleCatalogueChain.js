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

        var seenRoleNames  = {};
        var seenClients    = {};
        var seenBandGrades = {};
        var seenCountries  = {};
        var roleNames  = [];
        var clients    = [];
        var bandGrades = [];
        var countries  = [];

        for (var i = 0; i < items.length; i++) {
          var rn = items[i].role_name;
          if (rn && !seenRoleNames[rn])  { seenRoleNames[rn] = true;  roleNames.push({ value: rn, label: rn }); }
          var cn = items[i].client_name;
          if (cn && !seenClients[cn])    { seenClients[cn] = true;    clients.push({ value: cn, label: cn }); }
          var bg = items[i].band_grade;
          if (bg && !seenBandGrades[bg]) { seenBandGrades[bg] = true; bandGrades.push({ value: bg, label: bg }); }
          var co = items[i].country;
          if (co && !seenCountries[co])  { seenCountries[co] = true;  countries.push({ value: co, label: co }); }
        }

        var pageClientName = $page.variables.clientName;
        if (pageClientName && !seenClients[pageClientName]) {
          clients.push({ value: pageClientName, label: pageClientName });
        }

        roleNames.sort(function(a, b)  { return a.label.localeCompare(b.label); });
        clients.sort(function(a, b)    { return a.label.localeCompare(b.label); });
        bandGrades.sort(function(a, b) { return a.label.localeCompare(b.label); });
        countries.sort(function(a, b)  { return a.label.localeCompare(b.label); });

        $page.variables.roleNameOptionsADP.data  = roleNames;
        $page.variables.clientOptionsADP.data    = clients;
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
