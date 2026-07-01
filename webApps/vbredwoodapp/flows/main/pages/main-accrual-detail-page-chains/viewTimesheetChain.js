/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * "View Timesheet" from an accrual line — opens the Timesheet page with this
   * accrual's project and period preselected so that month's timesheet loads
   * automatically (the Timesheet page's loadTsProjectsChain reads these params).
   */
  class viewTimesheetChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      $application.variables.activeNav = 'main-accrual-timesheet';
      $application.variables.tsBackOrigin = 'accrual';   // Back → this Accrual Detail page
      $application.variables.tsBackAccrualId = $page.variables.accrualId;  // which accrual to return to
      await Actions.navigateToPage(context, {
        page: 'main-accrual-timesheet',
        params: {
          projectName: $page.variables.ad_projName,
          year: $page.variables.ad_periodYear,
          month: $page.variables.ad_periodMonth
        }
      });
    }
  }

  return viewTimesheetChain;
});
