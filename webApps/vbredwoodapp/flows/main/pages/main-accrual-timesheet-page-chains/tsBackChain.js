/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Back from the Timesheet page — destination depends on where it was opened
   * from ($application.variables.tsBackOrigin):
   *   - 'accrual' → the Accrual Detail page it was opened from (via
   *                 "View Timesheet" on that accrual).
   *   - otherwise → the Timesheet projects list (the normal entry point).
   */
  class tsBackChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var origin    = $application && $application.variables && $application.variables.tsBackOrigin;
      var accrualId = $application && $application.variables && $application.variables.tsBackAccrualId;

      if (origin === 'accrual') {
        $application.variables.activeNav = 'main-accrual-list';
        var name = $page.variables.selectedProjectName || $page.variables.projectName;
        if (accrualId != null) {
          await Actions.navigateToPage(context, {
            page: 'main-accrual-detail',
            params: { accrualId: accrualId, projectName: name }
          });
        } else {
          // Fallback (no accrual id carried) — the project's accrual period list.
          var pk = $page.variables.ts_projPk;
          await Actions.navigateToPage(context, {
            page: 'main-accrual-project',
            params: pk != null ? { projectId: pk, projectName: name } : { projectName: name }
          });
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
