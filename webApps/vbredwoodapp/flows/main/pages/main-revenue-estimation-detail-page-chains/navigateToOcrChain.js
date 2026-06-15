/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToOcrChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId     = $page.variables.estimationId;
      var estimation       = $page.variables.estimation;
      var estimationNumber = estimation && estimation.estimation_number;
      var estimationStatus = estimation && estimation.status;
      var startDate        = estimation && estimation.start_date;
      var transEndDate     = estimation && estimation.transition_end_date;
      var endDate          = estimation && estimation.end_date;

      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-ocr',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber || '',
          estimationStatus: estimationStatus || '',
          startDate:        startDate    || '',
          transEndDate:     transEndDate || '',
          endDate:          endDate      || ''
        }
      });
    }
  }

  return navigateToOcrChain;
});
