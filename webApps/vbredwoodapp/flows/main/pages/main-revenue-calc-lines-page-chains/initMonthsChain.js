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

  class initMonthsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      const months = getMonthsBetween(
        $page.variables.startDate,
        $page.variables.endDate
      );

      const defs = $page.variables.lineDefs || [];

      // Per-month Actual Volume entered per line on the calculation page,
      // keyed by lineId — used to pre-populate every month row for that line.
      const actualsByLine = {};
      ($page.variables.lineActuals || []).forEach(function(l) {
        actualsByLine[l.lineId] = l.actualVolume;
      });

      const rows = [];

      // One row per line, per month in the project period.
      defs.forEach(function(def) {
        const av = actualsByLine[def.lineId];
        months.forEach(function(m) {
          rows.push({
            rowId: def.lineId + '_' + m,
            lineId: def.lineId,
            month: m,
            itemName: def.itemName,
            unitName: def.unitName,
            baselineVolume: def.baselineVolume,
            estimatedVolume: def.estimatedVolume,
            rate: def.rate,
            actualVolume: (av !== undefined && av !== null && av !== '') ? av : null
          });
        });
      });

      // Same array reference for both, so the editable Actual Volume cells
      // (bound to $variables.monthLines[cell.index]) persist into the rows the
      // table renders.
      $page.variables.monthLines = rows;
      $page.variables.monthLinesADP.data = rows;
    }
  }

  return initMonthsChain;
});
