/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAccrualDetailChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var pk = $page.variables.pendingOpenProjectPk;
      var name = $page.variables.pendingOpenProject;
      if (pk == null) return;
      $application.variables.activeNav = 'main-accrual-list';
      // Open the per-project accruals screen (Create Accrual + that project's accruals).
      await Actions.navigateToPage(context, {
        page: 'main-accrual-project',
        params: { projectId: pk, projectName: name }
      });
    }
  }

  return openAccrualDetailChain;
});
