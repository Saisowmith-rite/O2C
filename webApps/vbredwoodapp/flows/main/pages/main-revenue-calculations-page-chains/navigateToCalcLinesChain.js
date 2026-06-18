/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToCalcLinesChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      // Persist the whole form to application scope so it survives the trip to
      // the details page and back (page variables otherwise reset on re-entry).
      $application.variables.volumeCalcState = {
        revenueModel:     $page.variables.calcHeader_revenueModel,
        clientName:       $page.variables.calcHeader_clientName,
        opportunityName:  $page.variables.calcHeader_opportunityName,
        currency:         $page.variables.calcHeader_currency,
        contractNumber:   $page.variables.calcHeader_contractNumber,
        projectNumber:    $page.variables.calcHeader_projectNumber,
        startDate:        $page.variables.period_startDate,
        endDate:          $page.variables.period_endDate,
        transitionEndDate:$page.variables.period_transitionEndDate,
        calcMonth:        $page.variables.calcMonth,
        linesArray:       $page.variables.linesArray
      };

      // Pass the per-month Actual Volume entered per line so the details page
      // can pre-populate every month row for that line.
      const lineActuals = ($page.variables.linesArray || []).map(function(l) {
        return { lineId: l.lineId, actualVolume: l.actualVolume };
      });

      await Actions.navigateToPage(context, {
        page: 'main-revenue-calc-lines',
        params: {
          startDate:   $page.variables.period_startDate || '',
          endDate:     $page.variables.period_endDate   || '',
          lineActuals: lineActuals
        }
      });
    }
  }

  return navigateToCalcLinesChain;
});
