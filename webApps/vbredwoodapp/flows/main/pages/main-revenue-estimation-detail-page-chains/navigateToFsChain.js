/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToFsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      var estimationNumber = ($page.variables.estimation && $page.variables.estimation.estimation_number) || '';
      var estimationStatus = ($page.variables.estimation && $page.variables.estimation.status)            || '';
      var totalCost        = $page.variables.estTotalCost      || 0;
      var grossRevenue     = $page.variables.estGrossRevenue   || 0;
      var grossMarginPct   = $page.variables.estGrossMarginPct || 0;
      var currencyCode     = ($page.variables.estimation && $page.variables.estimation.currency_code) || 'INR';

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-financial-summary',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber,
          estimationStatus: estimationStatus,
          totalCost:        totalCost,
          grossRevenue:     grossRevenue,
          grossMarginPct:   grossMarginPct,
          currencyCode:     currencyCode,
          clientName:      $page.variables.estClientName        || '',
          opportunityName: $page.variables.estOpportunityName   || '',
          rateCardNumber:  $page.variables.estRateCardNumber    || '',
          revenueModel:    $page.variables.estRevenueModel      || '',
          contractNumber:  $page.variables.estContractNumber    || '',
          projectNumber:   $page.variables.estProjectNumber     || '',
          startDate:       $page.variables.estStartDate         || '',
          endDate:         $page.variables.estEndDate           || '',
          transEndDate:    $page.variables.estTransitionEndDate || '',
          durationMonths:  $page.variables.estDurationMonths    || 0
        }
      });
    }
  }

  return navigateToFsChain;
});
