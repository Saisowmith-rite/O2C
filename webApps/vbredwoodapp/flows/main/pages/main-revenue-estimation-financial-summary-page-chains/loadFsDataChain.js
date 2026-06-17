/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadFsDataChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      /* 1. Recompute P&L so oc_est_pnl_monthly reflects current RLS + GI data */
      try {
        await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveEstimation',
          uriParams: { id: estimationId },
          body: { user: 'system' }
        });
      } catch (e) {
        console.warn('[loadFsData] saveEstimation failed:', e && e.message);
      }

      /* 2. Fetch year-aggregated P&L rows */
      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getPnlByYear',
          uriParams: { id: estimationId }
        });

        if (!resp.ok) throw new Error('HTTP ' + resp.status);

        var raw  = resp.body || {};
        var rows = Array.isArray(raw.items) ? raw.items : (Array.isArray(raw) ? raw : []);
        if (rows.length === 0) return;

        rows.sort(function(a, b) { return (a.year_index || 0) - (b.year_index || 0); });

        /* 3. Map DB column names → JS keys and build YOY arrays */
        var FIELDS = [
          ['laborRevenue',        'labor_revenue'],
          ['volumeRevenue',       'volume_revenue'],
          ['grossRevenue',        'gross_revenue'],
          ['discount',            'discount'],
          ['netRevenue',          'net_revenue'],
          ['resourceCosts',       'resource_cost'],
          ['otherDirectLabor',    'other_direct_labor'],
          ['otherDirectNonLabor', 'other_direct_non_labor'],
          ['totalDirectCosts',    'total_direct_cost'],
          ['directGrossMargin',   'direct_gm'],
          ['travel',              'travel_cost'],
          ['contingency',         'contingency_cost'],
          ['commission',          'commission_cost'],
          ['innovationFund',      'innovation_cost'],
          ['mgmtOverheads',       'mgmt_overhead'],
          ['grossMargin',         'gross_margin'],
          ['sgaCosts',            'sga_cost'],
          ['totalCosts',          'total_cost'],
          ['operatingMargin',     'operating_margin'],
          ['billedHours',         'billed_hrs'],
          ['workingHours',        'working_hrs']
        ];

        /* Sum totals across all year groups */
        var totals = {};
        FIELDS.forEach(function(pair) {
          totals[pair[1]] = rows.reduce(function(s, r) { return s + (Number(r[pair[1]]) || 0); }, 0);
        });

        /* Headcount: weighted average across years */
        var hcMon  = rows.reduce(function(s, r) { return s + (Number(r.head_count) || 0) * (Number(r.month_count) || 1); }, 0);
        var monCnt = rows.reduce(function(s, r) { return s + (Number(r.month_count) || 1); }, 0);
        var totalHC = monCnt > 0 ? Math.round(hcMon / monCnt * 100) / 100 : 0;

        /* pnl[key] = [total, year_index_0, year_index_1, ...] */
        var pnl = { headCount: [totalHC] };
        rows.forEach(function(r) { pnl.headCount.push(Number(r.head_count) || 0); });

        FIELDS.forEach(function(pair) {
          var key   = pair[0];
          var dbCol = pair[1];
          pnl[key]  = [Math.round(totals[dbCol] * 100) / 100];
          rows.forEach(function(r) { pnl[key].push(Number(r[dbCol]) || 0); });
        });

        /* Derived percentage metrics */
        function pct(num, denom) {
          return denom !== 0 ? Math.round(num / denom * 10000) / 100 : 0;
        }

        pnl.directGrossMarginPct = [pct(pnl.directGrossMargin[0], pnl.netRevenue[0])];
        pnl.grossMarginPct       = [pct(pnl.grossMargin[0],       pnl.netRevenue[0])];
        pnl.operatingMarginPct   = [pct(pnl.operatingMargin[0],   pnl.netRevenue[0])];

        rows.forEach(function(r) {
          var nr  = Number(r.net_revenue)     || 0;
          pnl.directGrossMarginPct.push(pct(Number(r.direct_gm)        || 0, nr));
          pnl.grossMarginPct.push(      pct(Number(r.gross_margin)      || 0, nr));
          pnl.operatingMarginPct.push(  pct(Number(r.operating_margin)  || 0, nr));
        });

        /* Resource summary rate metrics (per billed/working hour) */
        function rate(num, hrs) { return hrs > 0 ? Math.round(num / hrs * 100) / 100 : 0; }

        var tBH = pnl.billedHours[0],   tWH = pnl.workingHours[0];
        var tGR = pnl.grossRevenue[0],  tNR = pnl.netRevenue[0];
        var tDC = pnl.totalDirectCosts[0], tRC = pnl.resourceCosts[0];

        pnl.grossBillRate     = [rate(tGR, tBH)];
        pnl.netBillRate       = [rate(tNR, tBH)];
        pnl.totalDirectCostWH = [rate(tDC, tWH)];
        pnl.totalDirectCostBH = [rate(tDC, tBH)];
        pnl.laborCostWH       = [rate(tRC, tWH)];
        pnl.laborCostBH       = [rate(tRC, tBH)];

        rows.forEach(function(r) {
          var bh  = Number(r.billed_hrs)        || 0;
          var wh  = Number(r.working_hrs)        || 0;
          var gr  = Number(r.gross_revenue)      || 0;
          var nr  = Number(r.net_revenue)        || 0;
          var dc  = Number(r.total_direct_cost)  || 0;
          var rc  = Number(r.resource_cost)      || 0;
          pnl.grossBillRate.push(    rate(gr, bh));
          pnl.netBillRate.push(      rate(nr, bh));
          pnl.totalDirectCostWH.push(rate(dc, wh));
          pnl.totalDirectCostBH.push(rate(dc, bh));
          pnl.laborCostWH.push(      rate(rc, wh));
          pnl.laborCostBH.push(      rate(rc, bh));
        });

        /* 4. Inject into page module and trigger KO re-render */
        $page.functions.setYoyData(pnl);
        $page.variables.pnlVersion = ($page.variables.pnlVersion || 0) + 1;

        /* 5. Update KPI cards with fresh totals */
        $page.variables.totalCost      = pnl.totalCosts[0];
        $page.variables.grossRevenue   = pnl.grossRevenue[0];
        $page.variables.grossMarginPct = pnl.grossMarginPct[0];

      } catch (err) {
        console.error('[loadFsData] failed:', err && (err.message || err));
      }
    }
  }

  return loadFsDataChain;
});
