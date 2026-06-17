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

      // Only override the default 12-month list when we actually derived
      // months from the project period dates.
      if (months.length > 0) {
        const opts = months.map(function(m) { return { value: m, label: m }; });
        $page.variables.monthOptions = opts;
        $page.variables.monthOptionsADP.data = opts;
      }

      const newLines = $page.variables.linesArray.map(function(line) {
        return Object.assign({}, line, {
          months: months,
          selectedMonths: line.selectedMonths || []
        });
      });

      $page.variables.linesArray = newLines;
      $page.variables.linesADP.data = newLines;
    }
  }

  return initMonthsChain;
});
