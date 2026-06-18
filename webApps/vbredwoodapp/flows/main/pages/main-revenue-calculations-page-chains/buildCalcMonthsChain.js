/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  const MONTH_NAMES = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  // Read year + 0-based month from the date string with no timezone shift.
  // Handles ISO (YYYY-MM-DD) and the display format (DD/MM/YYYY).
  function parseYearMonth(str) {
    const s = String(str).trim();
    if (!s) { return null; }
    let m = /^(\d{4})-(\d{2})/.exec(s);
    if (m) { return { year: parseInt(m[1], 10), month: parseInt(m[2], 10) - 1 }; }
    m = /^(\d{1,2})\/(\d{1,2})\/(\d{4})/.exec(s);
    if (m) { return { year: parseInt(m[3], 10), month: parseInt(m[2], 10) - 1 }; }
    const d = new Date(s);
    if (isNaN(d.getTime())) { return null; }
    return { year: d.getFullYear(), month: d.getMonth() };
  }

  function getMonthsBetween(startStr, endStr) {
    if (!startStr || !endStr) { return []; }
    const s = parseYearMonth(startStr);
    const e = parseYearMonth(endStr);
    if (!s || !e) { return []; }
    const months = [];
    let year = s.year;
    let month = s.month;
    while (year < e.year || (year === e.year && month <= e.month)) {
      months.push(MONTH_NAMES[month] + ' ' + year);
      month += 1;
      if (month > 11) { month = 0; year += 1; }
    }
    return months;
  }

  class buildCalcMonthsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      const months = getMonthsBetween(
        $page.variables.period_startDate,
        $page.variables.period_endDate
      );

      // Number of months in the project period — this drives the Calculation
      // Lines aggregation (volumes/revenue scale by it).
      $page.variables.periodMonthCount = months.length;

      $page.variables.calcMonthOptions = months.map(function(m) {
        return { value: m, label: m };
      });

      // Drop any previously chosen months that are no longer in range.
      if (Array.isArray($page.variables.calcMonth) && $page.variables.calcMonth.length) {
        $page.variables.calcMonth = $page.variables.calcMonth.filter(function(m) {
          return months.indexOf(m) !== -1;
        });
      }
    }
  }

  return buildCalcMonthsChain;
});
