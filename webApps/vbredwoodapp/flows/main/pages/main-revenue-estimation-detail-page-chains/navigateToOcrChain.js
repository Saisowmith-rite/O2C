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
      var totalCost        = $page.variables.estTotalCost      || 0;
      var grossRevenue     = $page.variables.estGrossRevenue   || 0;
      var grossMarginPct   = $page.variables.estGrossMarginPct || 0;
      var currencyCode     = $page.variables.estCurrencyCode   || 'INR';

      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-ocr',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber || '',
          estimationStatus: estimationStatus || '',
          estIsLatest:      ($page.variables.estIsLatest !== false),
          versionNo:        (estimation && estimation.version_no) || '',
          startDate:        startDate    || '',
          transEndDate:     transEndDate || '',
          endDate:          endDate      || '',
          totalCost:        totalCost        || 0,
          grossRevenue:     grossRevenue     || 0,
          grossMarginPct:   grossMarginPct   || 0,
          currencyCode:     currencyCode     || 'INR',
          clientName:      $page.variables.estClientName      || '',
          opportunityName: $page.variables.estOpportunityName || '',
          rateCardNumber:  $page.variables.estRateCardNumber  || '',
          revenueModel:    $page.variables.estRevenueModel    || '',
          contractNumber:  $page.variables.estContractNumber  || '',
          projectNumber:   $page.variables.estProjectNumber   || '',
          durationMonths:  $page.variables.estDurationMonths  || 0
        }
      });
    }
  }

  return navigateToOcrChain;
});
