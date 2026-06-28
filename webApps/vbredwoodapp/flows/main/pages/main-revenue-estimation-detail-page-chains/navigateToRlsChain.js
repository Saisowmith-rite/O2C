/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId     = $page.variables.estimationId;
      var estimation       = $page.variables.estimation;
      var estimationNumber = estimation && estimation.estimation_number;
      var estimationStatus = estimation && estimation.status;
      var totalCost        = $page.variables.estTotalCost      || 0;
      var grossRevenue     = $page.variables.estGrossRevenue   || 0;
      var grossMarginPct   = $page.variables.estGrossMarginPct || 0;
      var currencyCode     = $page.variables.estCurrencyCode   || 'INR';
      var revenueModel     = $page.variables.estRevenueModel   || '';

      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-rls',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber || '',
          estimationStatus: estimationStatus || '',
          totalCost:        totalCost        || 0,
          grossRevenue:     grossRevenue     || 0,
          grossMarginPct:   grossMarginPct   || 0,
          currencyCode:     currencyCode     || 'INR',
          revenueModel:     revenueModel
        }
      });
    }
  }

  return navigateToRlsChain;
});
