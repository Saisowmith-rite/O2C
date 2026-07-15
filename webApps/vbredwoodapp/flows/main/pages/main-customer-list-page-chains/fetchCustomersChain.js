/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomersChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      try {
        // Read via the custom oc.masters GET handler (p_items_per_page => 0) so
        // ALL customers come back in one response — not the 25-row auto-REST page.
        // nocache: unique URL per fetch (avoids stale browser/offline cache).
        var ORDS_BASE = $application.variables.ordsBaseUrl;
        const resp = await fetch(ORDS_BASE + '/oc/masters/customers?nocache=' + Date.now(),
          { credentials: 'include', headers: { 'Accept': 'application/json' } });
        const response = { ok: resp.ok, status: resp.status, statusText: resp.statusText,
          body: resp.ok ? await resp.json() : {} };

        if (response.ok) {
          var customers = response.body.items || [];
          customers.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });
          var groupsMap = $page.variables.groupsMap || {};
          customers.forEach(function(c) {
            c.group_name = groupsMap[c.group_id] || '';
          });

          $page.variables.allCustomers = customers;
          $page.variables.customersADP.data = customers;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch customers: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load customers.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return fetchCustomersChain;
});
