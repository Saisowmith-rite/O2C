/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class accrualNavChain extends ActionChain {

    async run(context, { page, nav, projectName, year, month } = {}) {
      if (!page) return;
      context.$application.variables.activeNav = nav || page;
      // Forward optional context (e.g. View Timesheet -> project + period).
      var params = {};
      if (projectName) params.projectName = projectName;
      if (year != null && year !== '') params.year = year;
      if (month != null && month !== '') params.month = month;
      await Actions.navigateToPage(context, { page: page, params: params });
    }
  }

  return accrualNavChain;
});
