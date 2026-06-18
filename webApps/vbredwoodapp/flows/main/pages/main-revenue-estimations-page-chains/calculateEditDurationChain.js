/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class calculateEditDurationChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var startRaw = $page.variables.editEst_startDate;
      var endRaw   = $page.variables.editEst_endDate;

      if (!startRaw || !endRaw) {
        $page.variables.editEst_durationMonths = '';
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
        $page.variables.editEst_durationMonths = '';
        return;
      }

      /* Inclusive month count — matches New Estimation dialog: Jun-2026 to Jun-2028 = 25 */
      var months = (endYear - startYear) * 12 + (endMonth - startMonth) + 1;

      $page.variables.editEst_durationMonths = months > 0 ? String(months) : '';
    }
  }

  return calculateEditDurationChain;
});
