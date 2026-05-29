/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditCustomerChain extends ActionChain {

    async run(context, { customerId } = {}) {
      const { $page } = context;

      if (!customerId) return;

      var customers = $page.variables.allCustomers || [];
      var row = customers.find(function(c) { return c.customer_id === customerId; });
      if (!row) return;

      // Capture old values for audit comparison on save
      $page.variables.auditOldRecord = {
        entity_type: 'Customer',
        entity_id:   row.customer_id,
        entity_name: row.customer_name,
        old_value:   'Name: ' + row.customer_name + ' | Group: ' + (row.group_name || row.group_id)
      };

      $page.variables.editingCustomerId = customerId;
      $page.variables.newCustomerRecord = {
        group_id:       row.group_id,
        customer_name:  row.customer_name,
        customer_code:  row.customer_code || '',
        effective_date: row.effective_date || null
      };
      document.getElementById('addCustomerDialog').open();
    }
  }

  return openEditCustomerChain;
});
