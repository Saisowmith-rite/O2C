/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Back from the Timesheet page — destination depends on where it was opened
   * from ($application.variables.tsBackOrigin):
   *   - 'accrual' → the project's Accrual Confirmation screen (opened via
   *                 "View Timesheet" on an accrual).
   *   - otherwise → the Timesheet projects list (the normal entry point).
   */
  class tsBackChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var origin = $application && $application.variables && $application.variables.tsBackOrigin;

      if (origin === 'accrual') {
        $application.variables.activeNav = 'main-accrual-list';
        var pk   = $page.variables.ts_projPk;
        var name = $page.variables.selectedProjectName || $page.variables.projectName;
        if (pk != null) {
          await Actions.navigateToPage(context, {
            page: 'main-accrual-project',
            params: { projectId: pk, projectName: name }
          });
        } else {
          await Actions.navigateToPage(context, { page: 'main-accrual-project', params: { projectName: name } });
        }
        return;
      }

      // Default: back to the Timesheet projects list.
      $application.variables.activeNav = 'main-timesheet-list';
      await Actions.navigateToPage(context, { page: 'main-timesheet-list' });
    }
  }

  return tsBackChain;
});
