/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToCbdChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-calc-breakdown',
        params: {
          estimationId:     estimationId,
          estimationNumber: $page.variables.estEstimationNumber || '',
          estimationStatus: $page.variables.estStatus           || '',
          startDate:        $page.variables.estStartDate        || '',
          endDate:          $page.variables.estEndDate          || '',
          transEndDate:     $page.variables.estTransitionEndDate || '',
          currencyCode:     $page.variables.estCurrencyCode     || 'INR'
        }
      });
    }
  }

  return navigateToCbdChain;
});
