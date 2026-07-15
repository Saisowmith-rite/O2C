/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Back from Accrual Detail -> the project's accruals screen (if known),
   * otherwise the Accrual Confirmation list.
   */
  class adBackChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var pk = $page.variables.ad_projPk;
      if (pk != null) {
        $application.variables.activeNav = 'main-accrual-list';
        await Actions.navigateToPage(context, {
          page: 'main-accrual-project',
          params: { projectId: pk, projectName: $page.variables.ad_projName }
        });
      } else {
        $application.variables.activeNav = 'main-accrual-list';
        await Actions.navigateToPage(context, { page: 'main-accrual-list' });
      }
    }
  }

  return adBackChain;
});
