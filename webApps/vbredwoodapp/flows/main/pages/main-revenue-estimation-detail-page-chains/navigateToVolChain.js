/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToVolChain extends ActionChain {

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

      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-volume',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber || $page.variables.estEstimationNumber || '',
          estimationStatus: estimationStatus || $page.variables.estStatus || '',
          estIsLatest:      ($page.variables.estIsLatest !== false),
          versionNo:        (estimation && estimation.version_no) || '',
          clientName:       $page.variables.estClientName      || '',
          opportunityName:  $page.variables.estOpportunityName || '',
          revenueModel:     $page.variables.estRevenueModel    || '',
          contractNumber:   $page.variables.estContractNumber  || '',
          projectNumber:    $page.variables.estProjectNumber   || '',
          startDate:        $page.variables.estStartDate       || '',
          endDate:          $page.variables.estEndDate         || '',
          transEndDate:     $page.variables.estTransitionEndDate || '',
          totalCost:        totalCost      || 0,
          grossRevenue:     grossRevenue   || 0,
          grossMarginPct:   grossMarginPct || 0,
          currencyCode:     currencyCode   || 'INR',
          rateCardNumber:  $page.variables.estRateCardNumber  || '',
          durationMonths:  $page.variables.estDurationMonths  || 0
        }
      });
    }
  }

  return navigateToVolChain;
});
