/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Recompute the Head-Count band + grand totals from the CURRENT monthly HC
     values (after an inline edit) — without rebuilding the month schedule.
     Cost = Σhc × billHrs/day × 21 × corpRate; Revenue uses billRate. */
  class recalcHcTotalsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var years    = $page.variables.newRls_headcountYears || [];
      var corpRate = parseFloat($page.variables.newRls_corpRate)   || 0;
      var billRate = parseFloat($page.variables.newRls_billRate)   || 0;
      var billHrs  = parseFloat($page.variables.newRls_billHrsDay) || 8;
      var workDays = 21;

      function fmt(n) { return n > 0 ? n.toLocaleString('en-IN', { maximumFractionDigits: 0 }) : '—'; }

      var grandHC = 0;
      years.forEach(function (b) {
        var ms = b.months || [];
        var bandHC = ms.reduce(function (s, m) { return s + (parseFloat(m.value) || 0); }, 0);
        b.cost         = fmt(bandHC * billHrs * workDays * corpRate);
        b.revenue      = fmt(bandHC * billHrs * workDays * billRate);
        b.avgHeadcount = (ms.length ? Math.round((bandHC / ms.length) * 100) / 100 : 0).toFixed(2);
        grandHC += bandHC;
      });

      // Do NOT reassign newRls_headcountYears — that regenerates the HC table's data
      // provider and tears down the cell being edited (which reverts the typed value).
      // The band cost/revenue are mutated in place above; setting the total vars below
      // re-evaluates the totals line, which reads those updated band values.
      $page.variables.newRls_totalCost    = fmt(grandHC * billHrs * workDays * corpRate);
      $page.variables.newRls_totalRevenue = fmt(grandHC * billHrs * workDays * billRate);
    }
  }

  return recalcHcTotalsChain;
});
