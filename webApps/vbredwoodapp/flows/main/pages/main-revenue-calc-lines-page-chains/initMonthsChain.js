/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  const MONTH_NAMES = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  function getMonthsBetween(startStr, endStr) {
    if (!startStr || !endStr) {
      return [];
    }

    const start = new Date(startStr);
    const end   = new Date(endStr);
    const months = [];
    const cur = new Date(start.getFullYear(), start.getMonth(), 1);

    while (cur <= end) {
      months.push(MONTH_NAMES[cur.getMonth()] + ' ' + cur.getFullYear());
      cur.setMonth(cur.getMonth() + 1);
    }

    return months;
  }

  class initMonthsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      const months = getMonthsBetween(
        $page.variables.startDate,
        $page.variables.endDate
      );

      $page.variables.monthsList = months;

      const monthOptions = months.map(function(m) { return { value: m, label: m }; });

      // Populate the shared ADP — same pattern as loadCalcListChain
      $page.variables.monthOptionsADP.data = monthOptions;
      $page.variables.monthsList = months;

      // Stamp every line with the months array and reset selectedMonths
      $page.variables.linesArray = $page.variables.linesArray.map(line =>
        Object.assign({}, line, {
          months: months,
          selectedMonths: line.selectedMonths || []
        })
      );
    }
  }

  return initMonthsChain;
});
