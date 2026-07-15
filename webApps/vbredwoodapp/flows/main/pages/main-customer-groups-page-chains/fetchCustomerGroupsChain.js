/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomerGroupsChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      $page.variables.isFetching = true;

      try {
        // Read via the custom oc.masters GET handler (p_items_per_page => 0) so
        // ALL groups come back in one response — not the 25-row auto-REST page.
        // nocache: unique URL per fetch (avoids stale browser/offline cache).
        var ORDS_BASE = $application.variables.ordsBaseUrl;
        const resp = await fetch(ORDS_BASE + '/oc/masters/customer-groups?nocache=' + Date.now(),
          { credentials: 'include', headers: { 'Accept': 'application/json' } });
        const response = { ok: resp.ok, status: resp.status, statusText: resp.statusText,
          body: resp.ok ? await resp.json() : {} };

        if (response.ok) {
          var groups = response.body.items || [];
          groups.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });

          $page.variables.allCustomerGroups = groups;
          $page.variables.customerGroupsADP.data = groups;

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
