/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var [response, rolesResp, countriesResp] = await Promise.all([
          Actions.callRest(context, { endpoint: 'oc_estimation/getRlsLines', uriParams: { id: estimationId } }),
          Actions.callRest(context, { endpoint: 'oc_estimation/getCorpRoles' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCountries' })
        ]);

        var roleMap = {};
        if (rolesResp.ok) {
          var rawRoles = (rolesResp.body && rolesResp.body.items) || [];
          $page.variables.masterCorpRolesRaw = rawRoles;
          rawRoles.forEach(function(r) { roleMap[r.role_id] = r; });
          var roleOpts = rawRoles.map(function(r) {
            return { value: r.role_id, label: r.role_name + (r.grade ? ' (' + r.grade + ')' : '') };
          });
          roleOpts.sort(function(a, b) { return a.label.localeCompare(b.label); });
          $page.variables.clientRoleOptions.data = roleOpts;
        }

        if (countriesResp.ok) {
          var rawCountries = (countriesResp.body && countriesResp.body.items) || [];
          var countryOpts = rawCountries.map(function(c) {
            return { value: c.country_id, label: c.country_name };
          });
          countryOpts.sort(function(a, b) { return a.label.localeCompare(b.label); });
          $page.variables.countryOptions.data = countryOpts;
        }

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var body   = response.body || {};
        var items  = Array.isArray(body.items) ? body.items : (Array.isArray(body) ? body : []);

        /* Enrich with grade (from staffed role) and client_role_name (from client role id) */
        items = items.map(function(item) {
          var staffedRole = roleMap[item.role_id];
          if (staffedRole && !item.grade) {
            item.grade = staffedRole.grade || '';
          }
          var clientRole = roleMap[item.client_role_id];
          if (clientRole) {
            item.client_role_name = clientRole.role_name + (clientRole.grade ? ' (' + clientRole.grade + ')' : '');
          } else {
            item.client_role_name = '';
          }
          return item;
        });

        $page.variables.rlsADP.data = items;

        /* Build monthly summary */
        var monthly = Array.isArray(body.monthly_summary) ? body.monthly_summary : [];
        var months  = Array.isArray(body.month_headers)   ? body.month_headers   : [];

        /* Build column definitions: first col is row_label, rest are month cols */
        var cols = [{ headerText: 'Role', field: 'row_label', width: '200px', frozenEdge: 'start' }];
        months.forEach(function(m) {
          cols.push({ headerText: m.label, field: m.field, width: '100px' });
        });
        $page.variables.monthlySummaryColumns = cols;
        $page.variables.monthlySummaryADP.data = monthly;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: err.message || 'Failed to load Resource Loading Sheet.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadRlsChain;
});
