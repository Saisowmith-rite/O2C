/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomerGroupsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        // nocache cache-buster: unique URL per fetch so the deleted/created row
        // is never served from the browser / offline-persistence cache.
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCustomerGroups',
          uriParams: { nocache: Date.now() }
        });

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
