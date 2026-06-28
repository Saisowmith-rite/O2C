/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToCbdChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      var model      = $page.variables.estRevenueModel || '';
      var isTM       = model.indexOf('T&M') !== -1;
      var isCapacity = model === 'Capacity';
      var target = isTM       ? 'main-revenue-estimation-tm-breakdown'
                 : isCapacity ? 'main-revenue-estimation-capacity-breakdown'
                 :              'main-revenue-estimation-calc-breakdown';

      await Actions.navigateToPage(context, {
        page: target,
        params: {
          estimationId:     estimationId,
          estimationNumber: $page.variables.estEstimationNumber  || '',
          estimationStatus: $page.variables.estStatus            || '',
          startDate:        $page.variables.estStartDate         || '',
          endDate:          $page.variables.estEndDate           || '',
          transEndDate:     $page.variables.estTransitionEndDate || '',
          currencyCode:     $page.variables.estCurrencyCode      || 'INR',
          clientName:      $page.variables.estClientName        || '',
          opportunityName: $page.variables.estOpportunityName   || '',
          rateCardNumber:  $page.variables.estRateCardNumber    || '',
          revenueModel:    $page.variables.estRevenueModel      || '',
          contractNumber:  $page.variables.estContractNumber    || '',
          projectNumber:   $page.variables.estProjectNumber     || '',
          durationMonths:  $page.variables.estDurationMonths    || 0
        }
      });
    }
  }

  return navigateToCbdChain;
});
