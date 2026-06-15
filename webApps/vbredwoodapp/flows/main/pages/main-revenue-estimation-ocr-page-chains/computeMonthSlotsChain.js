/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class computeMonthSlotsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var startRaw = $page.variables.startDate;
      var endRaw   = $page.variables.endDate;
      var transRaw = $page.variables.transEndDate;

      /* If dates were not passed as nav params, fetch from backend */
      if (!startRaw || !endRaw) {
        try {
          var response = await Actions.callRest(context, {
            endpoint: 'oc_estimation/getEstimationById',
            uriParams: { id: $page.variables.estimationId }
          });
          if (response.ok && response.body) {
            var est = response.body;
            startRaw = est.start_date          || '';
            endRaw   = est.end_date            || '';
            transRaw = est.transition_end_date || '';
          }
        } catch (e) { /* silently continue */ }
      }

      if (!startRaw || !endRaw) {
        $page.variables.newOcr_flatMonths = [];
        $page.variables.newOcr_amounts    = {};
        $page.variables.newOcr_monthTotal = 0;
        return;
      }

      function parseDate(raw) {
        var s = raw.substring(0, 10).split('-');
        return { year: parseInt(s[0], 10), month: parseInt(s[1], 10) };
      }

      function monthLabel(year, month) {
        var names = ['', 'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
        return names[month] + ' ' + String(year).slice(2);
      }

      var start    = parseDate(startRaw);
      var end      = parseDate(endRaw);
      var transEnd = transRaw ? parseDate(transRaw) : null;

      var months = [];
      var cy = start.year, cm = start.month;

      while (cy < end.year || (cy === end.year && cm <= end.month)) {
        var isTransition = transEnd
          ? (cy < transEnd.year || (cy === transEnd.year && cm <= transEnd.month))
          : false;
        months.push({ label: monthLabel(cy, cm), isTransition: isTransition });
        cm++; if (cm > 12) { cm = 1; cy++; }
      }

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

      var flatMonths = [];
      var slot = 0;
      yearGroups.forEach(function(yg) {
        yg.months.forEach(function(m, mi) {
          flatMonths.push({
            slot:          slot,
            label:         m.label,
            yearLabel:     yg.yearLabel,
            isFirstInYear: mi === 0
          });
          slot++;
        });
      });

      var amounts = {};
      flatMonths.forEach(function(m) { amounts[String(m.slot)] = '0'; });

      $page.variables.newOcr_flatMonths = flatMonths;
      $page.variables.newOcr_amounts    = amounts;
      $page.variables.newOcr_monthTotal = 0;
    }
  }

  return computeMonthSlotsChain;
});
