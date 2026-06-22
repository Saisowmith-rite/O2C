/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToCbdChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      var isTM   = ($page.variables.estRevenueModel || '').indexOf('T&M') !== -1;
      var target = isTM
        ? 'main-revenue-estimation-tm-breakdown'
        : 'main-revenue-estimation-calc-breakdown';

      await Actions.navigateToPage(context, {
        page: target,
        params: {
          estimationId:     estimationId,
          estimationNumber: $page.variables.estEstimationNumber  || '',
          estimationStatus: $page.variables.estStatus            || '',
          startDate:        $page.variables.estStartDate         || '',
          endDate:          $page.variables.estEndDate           || '',
          transEndDate:     $page.variables.estTransitionEndDate || '',
          currencyCode:     $page.variables.estCurrencyCode      || 'INR'
        }
      });
    }
  }

  return navigateToCbdChain;
});
