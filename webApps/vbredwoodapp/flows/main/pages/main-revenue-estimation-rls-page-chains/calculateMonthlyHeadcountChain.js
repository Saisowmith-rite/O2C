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

      if (!startRaw || !endRaw) {
        $page.variables.newRls_yearGroups   = [];
        $page.variables.newRls_totalCost    = '';
        $page.variables.newRls_totalRevenue = '';
        return;
      }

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

      var start    = parseDate(startRaw);
      var end      = parseDate(endRaw);
      var transEnd = transRaw ? parseDate(transRaw) : null;

      /* Bail if date range is invalid */
      if (end.year < start.year || (end.year === start.year && end.month < start.month)) {
        $page.variables.newRls_yearGroups   = [];
        $page.variables.newRls_totalCost    = '';
        $page.variables.newRls_totalRevenue = '';
        return;
      }

      /* Build flat months list with headcount per month */
      var months = [];
      var cy = start.year, cm = start.month;

      while (cy < end.year || (cy === end.year && cm <= end.month)) {
        var dim = daysInMonth(cy, cm);
        var hc;

        if (cy === start.year && cm === start.month && cy === end.year && cm === end.month) {
          /* Single month span */
          hc = ((end.day - start.day + 1) / dim) * resCount * (allocPct / 100);
        } else if (cy === start.year && cm === start.month) {
          /* First partial month */
          hc = ((dim - start.day + 1) / dim) * resCount * (allocPct / 100);
        } else if (cy === end.year && cm === end.month) {
          /* Last partial month */
          hc = (end.day / dim) * resCount * (allocPct / 100);
        } else {
          hc = resCount * (allocPct / 100);
        }

        hc = Math.round(hc * 100) / 100;

        months.push({
          key:   cy + '-' + (cm < 10 ? '0' : '') + cm,
          label: monthLabel(cy, cm),
          value: String(hc),
          hcRaw: hc
        });

        cm++;
        if (cm > 12) { cm = 1; cy++; }
      }

      /* Group months: Year 0 (Transition) up to transEnd, then Year 1, Year 2 … */
      var yearGroups   = [];
      var transMonths  = [];
      var normalMonths = months;

      if (transEnd) {
        transMonths = months.filter(function(m) {
          var p  = m.key.split('-');
          var y  = parseInt(p[0], 10);
          var mo = parseInt(p[1], 10);
          return y < transEnd.year || (y === transEnd.year && mo <= transEnd.month);
        });
        normalMonths = months.filter(function(m) {
          var p  = m.key.split('-');
          var y  = parseInt(p[0], 10);
          var mo = parseInt(p[1], 10);
          return !(y < transEnd.year || (y === transEnd.year && mo <= transEnd.month));
        });
        if (transMonths.length > 0) {
          yearGroups.push({ yearLabel: 'YEAR 0 (TRANSITION)', months: transMonths });
        }
      }

      var idx = 0, yn = 1;
      while (idx < normalMonths.length) {
        yearGroups.push({ yearLabel: 'YEAR ' + yn, months: normalMonths.slice(idx, idx + 12) });
        idx += 12;
        yn++;
      }

      $page.variables.newRls_yearGroups = yearGroups;

      /* Cost / Revenue totals: sum(headcount × bill_hrs_day × 21 working days × rate) */
      var totalHCMonths = months.reduce(function(s, m) { return s + m.hcRaw; }, 0);
      var workDays   = 21;
      var totalCost    = totalHCMonths * billHrs * workDays * corpRate;
      var totalRevenue = totalHCMonths * billHrs * workDays * billRate;

      $page.variables.newRls_totalCost    = totalCost    > 0
        ? totalCost.toLocaleString('en-IN', { maximumFractionDigits: 0 })
        : '—';
      $page.variables.newRls_totalRevenue = totalRevenue > 0
        ? totalRevenue.toLocaleString('en-IN', { maximumFractionDigits: 0 })
        : '—';
    }
  }

  return calculateMonthlyHeadcountChain;
});
