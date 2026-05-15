/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCustomers'
        });

        if (response.ok) {
          var customers = response.body.items || [];
          // Sort by created_on ascending
          customers.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });
          var groupsMap = $page.variables.groupsMap || {};

          // Enrich each customer with group_name from the lookup map
          customers.forEach(function (c) {
            c.group_name = groupsMap[c.group_id] || '';
          });

          $page.variables.allCustomers = customers;
          await Actions.callChain(context, { chain: 'applyCustomerFiltersChain' });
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
