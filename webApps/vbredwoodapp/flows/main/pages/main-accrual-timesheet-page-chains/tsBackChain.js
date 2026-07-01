/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Back from the Timesheet page. When a project is in context (the page was
   * reached via "View Timesheet" from a project's accrual), return to that
   * project's accrual screen (main-accrual-project) so Back retraces the path
   * to the selected project — not the full project list. Falls back to the
   * accrual list only when no project is known (timesheet opened standalone).
   */
  class tsBackChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      $application.variables.activeNav = 'main-accrual-list';

      var pk   = $page.variables.ts_projPk;
      var name = $page.variables.selectedProjectName || $page.variables.projectName;

      if (pk != null) {
        await Actions.navigateToPage(context, {
          page: 'main-accrual-project',
          params: { projectId: pk, projectName: name }
        });
      } else if (name) {
        await Actions.navigateToPage(context, {
          page: 'main-accrual-project',
          params: { projectName: name }
        });
      } else {
        await Actions.navigateToPage(context, { page: 'main-accrual-list' });
      }
    }
  }

  return tsBackChain;
});
