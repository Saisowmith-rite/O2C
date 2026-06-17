/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeAddOpportunityDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.editingOpportunityId = null;
      $page.variables.newOppRecord = {
        opportunity_name: '',
        client_id:        null,
        status:           'Open'
      };

      document.getElementById('addOpportunityDialog').close();
    }
  }

  return closeAddOpportunityDialogChain;
});
