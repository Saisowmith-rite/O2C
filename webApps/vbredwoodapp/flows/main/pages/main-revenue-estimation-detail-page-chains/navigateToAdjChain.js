/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToAdjChain extends ActionChain {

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
      var rateCardId       = $page.variables.estRateCardId     || null;

      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-adjust',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber || $page.variables.estEstimationNumber || '',
          estimationStatus: estimationStatus || $page.variables.estStatus || '',
          estIsLatest:      ($page.variables.estIsLatest !== false),
          versionNo:        (estimation && estimation.version_no) || '',
          totalCost:        totalCost      || 0,
          grossRevenue:     grossRevenue   || 0,
          grossMarginPct:   grossMarginPct || 0,
          currencyCode:     currencyCode   || 'INR',
          revenueModel:     revenueModel,
          rateCardId:       rateCardId,
          clientName:      $page.variables.estClientName        || '',
          opportunityName: $page.variables.estOpportunityName   || '',
          rateCardNumber:  $page.variables.estRateCardNumber    || '',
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

  return navigateToAdjChain;
});
