/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToFsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId     = $page.variables.estimationId;
      var estimationNumber = $page.variables.estimation && $page.variables.estimation.estimation_number;
      var estimationStatus = $page.variables.estimation && $page.variables.estimation.status;
      var totalCost        = $page.variables.estimation && $page.variables.estimation.total_cost;
      var grossRevenue     = $page.variables.estimation && $page.variables.estimation.gross_revenue;
      var grossMarginPct   = $page.variables.estimation && $page.variables.estimation.gross_margin_pct;
      var currencyCode     = $page.variables.estimation && $page.variables.estimation.currency_code;

      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-financial-summary',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber || '',
          estimationStatus: estimationStatus || '',
          totalCost:        totalCost        || 0,
          grossRevenue:     grossRevenue     || 0,
          grossMarginPct:   grossMarginPct   || 0,
          currencyCode:     currencyCode     || 'INR'
        }
      });
    }
  }

  return navigateToFsChain;
});
