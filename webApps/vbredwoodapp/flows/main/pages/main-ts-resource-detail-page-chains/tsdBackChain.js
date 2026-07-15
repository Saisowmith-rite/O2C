/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /** Returns from the resource detail screen to the Timesheet page, passing the
   *  project + period back so that month's timesheet reloads (the selection and
   *  rows are otherwise lost on re-entry). */
  class tsdBackChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      await Actions.navigateToPage(context, {
        page: 'main-accrual-timesheet',
        params: {
          projectName: $page.variables.projectName,
          year:        $page.variables.year,
          month:       $page.variables.month
        }
      });
    }
  }

  return tsdBackChain;
});
