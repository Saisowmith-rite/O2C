/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddProjectChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.editingProjectId = null;
      $page.variables.newProjectRecord = {
        client: '', opportunity: '', opportunity_id: '', order_id: '',
        contract_id: '', project_name: '', project_id: '',
        currency: 'USD', revenue_model: 'Labor / T&M', start_date: '', end_date: ''
      };
      // No client selected yet — start with an empty Opportunity dropdown.
      // (projOppMap / projOppCodeMap cover all opportunities and stay intact.)
      $page.variables.oppOptionsADP.data = [];
      document.getElementById('projectDialog').open();
    }
  }

  return openAddProjectChain;
});
