/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToCalcLinesChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      await Actions.navigateToPage(context, {
        page: 'main-revenue-calc-lines',
        params: {
          startDate: $page.variables.period_startDate || '',
          endDate:   $page.variables.period_endDate   || ''
        }
      });
    }
  }

  return navigateToCalcLinesChain;
});
