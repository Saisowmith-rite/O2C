/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class calculateMonthlyHeadcountChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var startRaw = $page.variables.newRls_effStart;
      var endRaw   = $page.variables.newRls_effEnd;
      var transRaw = $page.variables.newRls_transEnd;
      var resCount = parseFloat($page.variables.newRls_resCount)  || 1;
      var allocPct = parseFloat($page.variables.newRls_allocPct)  || 100;
      var corpRate = parseFloat($page.variables.newRls_corpRate)  || 0;
      var billRate = parseFloat($page.variables.newRls_billRate)  || 0;
      var billHrs  = parseFloat($page.variables.newRls_billHrsDay)|| 8;

      function clear() {
        $page.variables.newRls_headcountADP.data = [];
        $page.variables.newRls_headcountColumns  = [];
        $page.variables.newRls_hasHeadcount      = false;
        $page.variables.newRls_totalCost         = '';
        $page.variables.newRls_totalRevenue      = '';
      }

      if (!startRaw || !endRaw) { clear(); return; }

      try {

        function parseDate(raw) {
          var s = raw.substring(0, 10).split('-');
          return { year: parseInt(s[0], 10), month: parseInt(s[1], 10), day: parseInt(s[2], 10) };
        }

        function daysInMonth(year, month) {
          var dim = [0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
          if (month === 2 && ((year % 4 === 0 && year % 100 !== 0) || year % 400 === 0)) return 29;
          return dim[month];
        }

        function monthLabel(year, month) {
          var names = ['', 'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
          return names[month] + ' ' + String(year).slice(2);
        }

        function fieldName(label) {
          return label.toLowerCase().replace(' ', '_');
        }

        var start    = parseDate(startRaw);
        var end      = parseDate(endRaw);
        var transEnd = transRaw ? parseDate(transRaw) : null;

        if (end.year < start.year || (end.year === start.year && end.month < start.month)) {
          clear(); return;
        }

        /* Build flat list of all months */
        var months = [];
        var cy = start.year, cm = start.month;

        while (cy < end.year || (cy === end.year && cm <= end.month)) {
          var dim = daysInMonth(cy, cm);
          var hc;

          if (cy === start.year && cm === start.month && cy === end.year && cm === end.month) {
            hc = ((end.day - start.day + 1) / dim) * resCount * (allocPct / 100);
          } else if (cy === start.year && cm === start.month) {
            hc = ((dim - start.day + 1) / dim) * resCount * (allocPct / 100);
          } else if (cy === end.year && cm === end.month) {
            hc = (end.day / dim) * resCount * (allocPct / 100);
          } else {
            hc = resCount * (allocPct / 100);
          }

          hc = Math.round(hc * 100) / 100;
          var lbl = monthLabel(cy, cm);

          months.push({
            label:        lbl,
            field:        fieldName(lbl),
            value:        String(hc),
            hcRaw:        hc,
            isTransition: transEnd
              ? (cy < transEnd.year || (cy === transEnd.year && cm <= transEnd.month))
              : false
          });

          cm++;
          if (cm > 12) { cm = 1; cy++; }
        }

        if (months.length === 0) { clear(); return; }

        /* Group into year bands */
        var transMonths  = transEnd ? months.filter(function(m) { return m.isTransition;  }) : [];
        var normalMonths = transEnd ? months.filter(function(m) { return !m.isTransition; }) : months;

        var yearGroups = [];
        if (transMonths.length > 0) {
          yearGroups.push({ yearLabel: 'YEAR 0 (TRANSITION)', months: transMonths });
        }
        var idx = 0, yn = 1;
        while (idx < normalMonths.length) {
          yearGroups.push({ yearLabel: 'YEAR ' + yn, months: normalMonths.slice(idx, idx + 12) });
          idx += 12; yn++;
        }

        /* Build oj-table columns: first col = Year Group, then one per month */
        var cols = [{ headerText: 'Year Group', field: 'yearLabel', width: '180px' }];
        months.forEach(function(m) {
          cols.push({ headerText: m.label, field: m.field, width: '78px' });
        });

        /* Build oj-table rows: one per year group */
        var rows = yearGroups.map(function(yg, gi) {
          var row = { rowId: 'yr' + gi, yearLabel: yg.yearLabel };
          yg.months.forEach(function(m) {
            row[m.field] = m.value;
          });
          return row;
        });

        /* Set table data BEFORE setting hasHeadcount so table is ready when it renders */
        $page.variables.newRls_headcountColumns  = cols;
        $page.variables.newRls_headcountADP.data = rows;
        $page.variables.newRls_hasHeadcount      = true;

        /* Totals: sum(hc × bill_hrs/day × 21 working days × rate) */
        var totalHC      = months.reduce(function(s, m) { return s + m.hcRaw; }, 0);
        var workDays     = 21;
        var totalCost    = totalHC * billHrs * workDays * corpRate;
        var totalRevenue = totalHC * billHrs * workDays * billRate;

        $page.variables.newRls_totalCost    = totalCost    > 0
          ? totalCost.toLocaleString('en-IN', { maximumFractionDigits: 0 })
          : '—';
        $page.variables.newRls_totalRevenue = totalRevenue > 0
          ? totalRevenue.toLocaleString('en-IN', { maximumFractionDigits: 0 })
          : '—';

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Head Count Error',
          message: err.message || 'Failed to calculate headcount breakdown.',
          type: 'error',
          displayMode: 'transient'
        });
        clear();
      }
    }
  }

  return calculateMonthlyHeadcountChain;
});
