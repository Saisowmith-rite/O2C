/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCustomersChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      try {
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
