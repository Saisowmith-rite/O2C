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
          customers.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });
          // Store for delete-group child validation
          $page.variables.allCustomers = customers;
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
      }
    }
  }

  return fetchCustomersChain;
});
