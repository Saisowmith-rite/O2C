/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Fired after an inline head-count edit (hcEditTrigger). Two jobs:
       1. Flush the editable view (newRls_hcView — kept current by the cells' two-way
          binding) back into the year bands (newRls_headcountYears), the source of truth
          for Save and the cost/revenue totals. Values are clamped to 1..Resource Count,
          and any month whose typed value differs from its band value is flagged
          is_override='Y' (Save + compute_pnl honor that flag).
       2. Recompute band + grand totals from the synced band values.
     newRls_headcountYears is NOT reassigned (that would tear the grid down mid-edit).
     newRls_hcView is only re-sliced when a value had to be clamped, so a valid in-range
     edit is never fought / reverted. */
  class recalcHcTotalsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var years    = $page.variables.newRls_headcountYears || [];
      var view     = $page.variables.newRls_hcView || [];
      var corpRate = parseFloat($page.variables.newRls_corpRate)   || 0;
      var billRate = parseFloat($page.variables.newRls_billRate)   || 0;
      var billHrs  = parseFloat($page.variables.newRls_billHrsDay) || 8;
      var cap      = parseFloat($page.variables.newRls_resCount) || 1;
      var workDays = 21;

      function fmt(n) { return n > 0 ? n.toLocaleString('en-IN', { maximumFractionDigits: 0 }) : '—'; }

      /* 1) Flush view -> bands (clamp to 0..cap, 2 dp; flag genuine edits as overrides). */
      var byId = {}, clamped = false;
      view.forEach(function (it) {
        var n = Math.round(Number(it.value) * 100) / 100;
        if (isNaN(n) || n < 0) n = 0;
        if (n > cap) n = cap;
        if (String(n) !== String(it.value)) { it.value = String(n); clamped = true; }
        byId[it.monthId] = String(n);
      });
      years.forEach(function (b) {
        (b.months || []).forEach(function (m) {
          if (Object.prototype.hasOwnProperty.call(byId, m.monthId) && byId[m.monthId] !== String(m.value)) {
            m.value = byId[m.monthId];
            m.isOverride = 'Y';
          }
        });
      });
      // Refresh the grid only when an out-of-range entry had to be corrected.
      if (clamped) { $page.variables.newRls_hcView = view.slice(); }

      /* 2) Recompute band + grand totals from the synced band values. */
      var grandHC = 0;
      years.forEach(function (b) {
        var ms = b.months || [];
        var bandHC = ms.reduce(function (s, m) { return s + (parseFloat(m.value) || 0); }, 0);
        b.cost         = fmt(bandHC * billHrs * workDays * corpRate);
        b.revenue      = fmt(bandHC * billHrs * workDays * billRate);
        b.avgHeadcount = (ms.length ? Math.round((bandHC / ms.length) * 100) / 100 : 0).toFixed(2);
        grandHC += bandHC;
      });
      $page.variables.newRls_totalCost    = fmt(grandHC * billHrs * workDays * corpRate);
      $page.variables.newRls_totalRevenue = fmt(grandHC * billHrs * workDays * billRate);
    }
  }

  return recalcHcTotalsChain;
});
