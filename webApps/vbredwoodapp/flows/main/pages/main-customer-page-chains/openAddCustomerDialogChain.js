/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddCustomerDialogChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      $page.variables.editingCustomerId = null;
      $page.variables.newCustomerRecord = { group_id: null, customer_name: '' };
      document.getElementById('addCustomerDialog').open();
    }
  }

  return openAddCustomerDialogChain;
});
