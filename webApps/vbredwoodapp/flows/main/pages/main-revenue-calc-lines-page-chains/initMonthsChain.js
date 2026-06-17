/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  const MONTH_NAMES = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  // Read year + 0-based month straight from an ISO date string (YYYY-MM-...)
  // so there is no UTC-vs-local timezone shift. Falls back to Date parsing.
  function parseYearMonth(str) {
    const m = /^(\d{4})-(\d{2})/.exec(String(str));
    if (m) {
      return { year: parseInt(m[1], 10), month: parseInt(m[2], 10) - 1 };
    }
    const d = new Date(str);
    if (isNaN(d.getTime())) {
      return null;
    }
    return { year: d.getFullYear(), month: d.getMonth() };
  }

  function getMonthsBetween(startStr, endStr) {
    if (!startStr || !endStr) {
      return [];
    }
    const s = parseYearMonth(startStr);
    const e = parseYearMonth(endStr);
    if (!s || !e) {
      return [];
    }
    const months = [];
    let year = s.year;
    let month = s.month;
    while (year < e.year || (year === e.year && month <= e.month)) {
      months.push(MONTH_NAMES[month] + ' ' + year);
      month += 1;
      if (month > 11) {
        month = 0;
        year += 1;
      }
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

      // Month options are strictly the months between Project Start Date and
      // Project End Date (passed from the calculation header). No fallback —
      // if no period is set, there are no months to pick.
      const opts = months.map(function(m) { return { value: m, label: m }; });
      $page.variables.monthOptions = opts;
      $page.variables.monthOptionsADP.data = opts;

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
