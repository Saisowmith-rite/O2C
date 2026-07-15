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
          estIsLatest:      ($page.variables.estIsLatest !== false),
          versionNo:        (estimation && estimation.version_no) || '',
          startDate:        (estimation && (estimation.start_date        || estimation.startDate))       || '',
          transEndDate:     (estimation && (estimation.transition_end_date || estimation.transitionEndDate || estimation.trans_end_date)) || '',
          endDate:          (estimation && (estimation.end_date          || estimation.endDate))         || '',
          totalCost:        $page.variables.estTotalCost      || 0,
          grossRevenue:     $page.variables.estGrossRevenue   || 0,
          grossMarginPct:   $page.variables.estGrossMarginPct || 0,
          currencyCode:     $page.variables.estCurrencyCode   || 'INR',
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

  return navigateToGiChain;
});
