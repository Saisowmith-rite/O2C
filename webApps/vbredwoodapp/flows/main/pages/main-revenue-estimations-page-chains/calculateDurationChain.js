/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class calculateDurationChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var startRaw = $page.variables.newEst_startDate;
      var endRaw   = $page.variables.newEst_endDate;

      if (!startRaw || !endRaw) {
        $page.variables.newEst_durationMonths = '';
        return;
      }

      /* oj-input-date stores ISO date strings: YYYY-MM-DD or 2026-06-15T00:00:00 */
      var startParts = startRaw.substring(0, 10).split('-');
      var endParts   = endRaw.substring(0, 10).split('-');

      var startYear  = parseInt(startParts[0], 10);
      var startMonth = parseInt(startParts[1], 10);
      var endYear    = parseInt(endParts[0], 10);
      var endMonth   = parseInt(endParts[1], 10);

      if (isNaN(startYear) || isNaN(endYear)) {
        $page.variables.newEst_durationMonths = '';
        return;
      }

      /* Inclusive month count — matches prototype: Jun-2026 to Jun-2028 = 25 */
      var months = (endYear - startYear) * 12 + (endMonth - startMonth) + 1;

      $page.variables.newEst_durationMonths = months > 0 ? String(months) : '';
    }
  }

  return calculateDurationChain;
});
