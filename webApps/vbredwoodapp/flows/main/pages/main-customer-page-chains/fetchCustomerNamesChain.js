define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomerNamesChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      try {
        var ORDS_BASE = $application.variables.ordsBaseUrl;
        const resp = await fetch(ORDS_BASE + '/oc/masters/customers?nocache=' + Date.now(),
          { credentials: 'include', headers: { 'Accept': 'application/json' } });
        const response = { ok: resp.ok, status: resp.status, statusText: resp.statusText,
          body: resp.ok ? await resp.json() : {} };

        if (response.ok) {
          var customerName = response.body.items || [];
          var map = $page.variables.groupsMap || {};

          var enriched = customerName.map(function(item) {
            return Object.assign({}, item, {
              group_name: map[item.group_id] || ''
            });
          });

          $page.variables.allCustomers = enriched;
          $page.variables.customersADP.data = enriched;

          $page.variables.customerNamesOptionsADP.data = enriched.map(function(item) {
            return {
              label: item.customer_name,
              value: item.customer_name
            };
          });
        }
      } catch (error) {
        console.error(error);
      }
    }
  }

  return fetchCustomerNamesChain;
});