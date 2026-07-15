/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddResourceChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.editingResId = null;
      $page.variables.newResourceRecord = {
        emp_name: '', emp_id: '', alloc_start: '', alloc_end: '',
        billing: 'Billable', res_type: 'Employee', country: 'India',
        client_role: '', grade: '', corp_cost: '', bill_rate: '',
        hrs_day: 8, alloc_pct: 100
      };
      // Build the Client Role list for the default country before showing the dialog.
      await Actions.callChain(context, { chain: 'raBuildRoleOptionsChain' });
      document.getElementById('resourceDialog').open();
    }
  }

  return openAddResourceChain;
});
