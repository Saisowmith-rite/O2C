/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomerGroupsChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      $page.variables.isFetching = true;

      try {
        var ORDS_BASE = $application.variables.ordsBaseUrl;
        const resp = await fetch(ORDS_BASE + '/oc/masters/customer-groups?nocache=' + Date.now(),
          { credentials: 'include', headers: { 'Accept': 'application/json' } });
        const response = { ok: resp.ok, status: resp.status, statusText: resp.statusText,
          body: resp.ok ? await resp.json() : {} };

        if (response.ok) {
          var groups = response.body.items || [];
          // Sort by created_on ascending
          groups.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });

          $page.variables.allCustomerGroups = groups;
          $page.variables.customerGroupsADP.data = groups;
          $page.variables.customerGroupsLovADP.data = groups;

          // Build a lookup map: group_id -> group_name
          var map = {};
          groups.forEach(function (g) {
            map[g.group_id] = g.group_name;
          });
          $page.variables.groupsMap = map;

          // Build distinct group-name LOV for the Customers filter
          var groupOpts = groups.map(function (g) {
            return { value: g.group_name, label: g.group_name };
          });
          $page.variables.groupOptionsADP.data = groupOpts;

        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch customer groups: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load customer groups.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return fetchCustomerGroupsChain;
});
