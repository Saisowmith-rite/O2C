/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };
  function num(v) { return (v == null || v === '') ? 0 : (isNaN(Number(v)) ? 0 : Number(v)); }
  function money(sym, n) { return sym + (Math.round(n * 100) / 100).toLocaleString('en-US'); }

  /* Month-1 Cost/hr & Rate/hr are the master and apply to every month.
     Recomputes per-month Total Cost / Revenue / Margin and the totals strip. */
  class elRecalcChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      var sym = SYM[$page.variables.el_currency] || '';
      var rows = $page.variables.elMonthRows || [];
      if (!rows.length) {
        $page.variables.elTotEfforts = '—';
        $page.variables.elTotCost = '—';
        $page.variables.elTotRev = '—';
        $page.variables.elTotMargin = '—';
        return;
      }

      var masterCost = num(rows[0].cost_hr);
      var masterRate = num(rows[0].rate_hr);
      var totE = 0, totC = 0, totR = 0;

      rows.forEach(function (r, i) {
        if (i > 0) { r.cost_hr = rows[0].cost_hr; r.rate_hr = rows[0].rate_hr; }  // propagate master
        var eff = num(r.efforts);
        var tc = eff * masterCost;
        var tr = eff * masterRate;
        r.total_cost = tc; r.total_rev = tr;
        r.margin = tr > 0 ? ((tr - tc) / tr * 100) : 0;
        r.total_cost_disp = money(sym, tc);
        r.total_rev_disp = money(sym, tr);
        r.margin_disp = r.margin.toFixed(1) + '%';
        totE += eff; totC += tc; totR += tr;
      });

      $page.variables.elMonthRows = rows.slice();
      $page.variables.elMonthsADP.data = $page.variables.elMonthRows;
      $page.variables.elTotEfforts = totE.toLocaleString('en-US');
      $page.variables.elTotCost = money(sym, totC);
      $page.variables.elTotRev = money(sym, totR);
      $page.variables.elTotMargin = totR > 0 ? (((totR - totC) / totR) * 100).toFixed(1) + '%' : '—';
    }
  }
  return elRecalcChain;
});
