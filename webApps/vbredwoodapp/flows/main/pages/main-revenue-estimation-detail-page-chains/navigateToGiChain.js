/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToGiChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      var estimation   = $page.variables.estimation;
      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-gi',
        params: {
          estimationId:     estimationId,
          estimationNumber: (estimation && estimation.estimation_number) || '',
          estimationStatus: (estimation && estimation.status)            || '',
          startDate:        (estimation && (estimation.start_date        || estimation.startDate))       || '',
          transEndDate:     (estimation && (estimation.transition_end_date || estimation.transitionEndDate || estimation.trans_end_date)) || '',
          endDate:          (estimation && (estimation.end_date          || estimation.endDate))         || '',
          totalCost:        (estimation && estimation.total_cost)        || 0,
          grossRevenue:     (estimation && estimation.gross_revenue)     || 0,
          grossMarginPct:   (estimation && estimation.gross_margin_pct)  || 0,
          currencyCode:     (estimation && estimation.currency_code)     || 'INR'
        }
      });
    }
  }

  return navigateToGiChain;
});
