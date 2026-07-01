/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /** Opens the selected project's monthly timesheet (main-accrual-timesheet),
   *  passing the project name so its timesheet loads automatically. */
  class openTsProjectChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var name = $page.variables.pendingTsProjectName;
      if (!name) return;
      $application.variables.activeNav = 'main-accrual-timesheet';
      $application.variables.tsBackOrigin = 'list';   // Back → Timesheet projects list
      await Actions.navigateToPage(context, {
        page: 'main-accrual-timesheet',
        params: { projectName: name }
      });
    }
  }

  return openTsProjectChain;
});
