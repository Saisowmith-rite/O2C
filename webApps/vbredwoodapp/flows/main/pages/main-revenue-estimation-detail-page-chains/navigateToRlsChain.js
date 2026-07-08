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
      // Project start date — used on the RLS page to stop a resource's Effective
      // Start Date from being set before the project starts. Normalize to ISO
      // date-only (yyyy-MM-dd), which is what oj-input-date's `min` expects.
      var projectStartDate = $page.variables.estStartDate
                             ? String($page.variables.estStartDate).substring(0, 10)
                             : '';
      // Project transition end date — caps a resource's Transition End Date so it
      // cannot extend past the project-level transition end. ISO date-only.
      var projectTransitionEndDate = $page.variables.estTransitionEndDate
                             ? String($page.variables.estTransitionEndDate).substring(0, 10)
                             : '';
      // Project end date — caps a resource's Effective End Date so it cannot
      // extend past the project end. ISO date-only.
      var projectEndDate = $page.variables.estEndDate
                             ? String($page.variables.estEndDate).substring(0, 10)
                             : '';

      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-rls',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber || '',
          estimationStatus: estimationStatus || '',
          estIsLatest:      ($page.variables.estIsLatest !== false),
          versionNo:        (estimation && estimation.version_no) || '',
          totalCost:        totalCost        || 0,
          grossRevenue:     grossRevenue     || 0,
          grossMarginPct:   grossMarginPct   || 0,
          currencyCode:     currencyCode     || 'INR',
          revenueModel:     revenueModel,
          projectStartDate: projectStartDate,
          projectTransitionEndDate: projectTransitionEndDate,
          projectEndDate: projectEndDate,
          clientName:      $page.variables.estClientName      || '',
          opportunityName: $page.variables.estOpportunityName || '',
          rateCardNumber:  $page.variables.estRateCardNumber  || '',
          contractNumber:  $page.variables.estContractNumber  || '',
          projectNumber:   $page.variables.estProjectNumber   || '',
          durationMonths:  $page.variables.estDurationMonths  || 0
        }
      });
    }
  }

  return navigateToRlsChain;
});
