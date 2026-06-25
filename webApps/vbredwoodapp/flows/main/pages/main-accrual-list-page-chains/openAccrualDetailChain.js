/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAccrualDetailChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var name = $page.variables.pendingOpenProject;
      if (!name) return;
      $application.variables.activeNav = 'main-accrual-list';
      await Actions.navigateToPage(context, {
        page: 'main-accrual-detail',
        params: { projectName: name }
      });
    }
  }

  return openAccrualDetailChain;
});
