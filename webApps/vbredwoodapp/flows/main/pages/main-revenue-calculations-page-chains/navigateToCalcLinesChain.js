/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToCalcLinesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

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
