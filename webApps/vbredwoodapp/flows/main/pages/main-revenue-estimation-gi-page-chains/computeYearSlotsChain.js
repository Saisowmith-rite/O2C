/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class computeYearSlotsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var startRaw = $page.variables.startDate;
      var endRaw   = $page.variables.endDate;
      var transRaw = $page.variables.transEndDate;

      /* Always self-fetch to get the freshest dates — nav params may lack transition_end_date */
      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getEstimationById',
          uriParams: { id: $page.variables.estimationId }
        });
        if (resp.ok && resp.body) {
          var b = resp.body;
          startRaw = b.start_date          || b.startDate          || startRaw;
          endRaw   = b.end_date            || b.endDate            || endRaw;
          transRaw = b.transition_end_date || b.transitionEndDate  || b.trans_end_date || transRaw;
        }
      } catch (e) { /* silently fall back to nav param dates */ }

      if (!startRaw || !endRaw) {
        $page.variables.gi_hasYear0  = false;
        $page.variables.gi_yearCount = 1;
        return;
      }

      /* Parse any ISO-like date string into {year, month}; returns null on failure */
      function parseDate(raw) {
        if (!raw) return null;
        var d = new Date(raw);
        if (!isNaN(d.getTime())) {
          return { year: d.getUTCFullYear(), month: d.getUTCMonth() + 1 };
        }
        /* Fallback: manual YYYY-MM-DD split */
        var s = String(raw).substring(0, 10).split('-');
        if (s.length === 3) {
          var y = parseInt(s[0], 10), m = parseInt(s[1], 10);
          if (!isNaN(y) && !isNaN(m)) return { year: y, month: m };
        }
        return null;
      }

      /* Inclusive month count — must match the app-wide duration convention used
         elsewhere (e.g. loadEstimationDetailChain.js): 01-Jan → 31-Jan next year
         is 13 months, not 12. Without the +1, a project just over a year
         boundary (e.g. 13 months) rounds down to a single Year 1 instead of
         spilling into Year 2. */
      function monthsBetween(from, to) {
        return (to.year - from.year) * 12 + (to.month - from.month) + 1;
      }

      var start = parseDate(startRaw);
      var end   = parseDate(endRaw);
      var trans = transRaw ? parseDate(transRaw) : null;

      if (!start || !end) {
        $page.variables.gi_hasYear0  = false;
        $page.variables.gi_yearCount = 1;
        return;
      }

      /* Number of months in each period (inclusive of both endpoints) */
      var totalMonths  = monthsBetween(start, end);
      var transMonths  = (trans && trans.year >= start.year) ? monthsBetween(start, trans) : 0;
      var normalMonths = totalMonths - transMonths;

      $page.variables.gi_hasYear0  = transMonths > 0;
      /* At least 1 year; partial years count as a full year (ceil) */
      $page.variables.gi_yearCount = Math.min(5, Math.max(1, Math.ceil(Math.max(1, normalMonths) / 12)));
    }
  }

  return computeYearSlotsChain;
});
