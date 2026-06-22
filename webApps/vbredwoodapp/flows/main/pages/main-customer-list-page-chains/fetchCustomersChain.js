/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        // nocache cache-buster: unique URL per fetch so the deleted/created row
        // is never served from the browser / offline-persistence cache.
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCustomers',
          uriParams: { nocache: Date.now() }
        });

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
