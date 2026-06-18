/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Replicates pkg_oc_estimation.get_year_index — pure month arithmetic, no Date objects */
  function getYearIndex(periodYear, periodMonth, startDateStr, transEndDateStr) {
    var pYM = periodYear * 12 + (periodMonth - 1);
    var refYM;
    if (transEndDateStr) {
      var tp  = transEndDateStr.split('-');
      var tYM = parseInt(tp[0]) * 12 + (parseInt(tp[1]) - 1);
      if (pYM <= tYM) return 0;
      refYM = tYM;
    } else {
      var sp = startDateStr.split('-');
      refYM  = parseInt(sp[0]) * 12 + (parseInt(sp[1]) - 1) - 1;
    }
    return Math.min(7, Math.max(1, Math.ceil((pYM - refYM) / 12)));
  }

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

  class loadFsDataChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      console.log('[loadFsData] start, estimationId=', estimationId);

      /* 1. Recompute P&L so oc_est_pnl_monthly reflects current RLS + GI data */
      try {
        var saveResp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveEstimation',
          uriParams: { id: estimationId },
          body: { user: 'system' }
        });
        console.log('[loadFsData] saveEstimation resp ok=', saveResp && saveResp.ok, 'status=', saveResp && saveResp.status);
      } catch (e) {
        console.warn('[loadFsData] saveEstimation threw:', e && (e.message || e));
      }

      /* 2. Load estimation header — need startDate + transitionEndDate for year grouping */
      var startDate = null, transEndDate = null;
      try {
        var estResp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getEstimationById',
          uriParams: { id: estimationId }
        });
        console.log('[loadFsData] getEstimationById ok=', estResp && estResp.ok);
        if (estResp.ok && estResp.body) {
          var est = estResp.body;
          startDate    = est.startDate    || est.start_date    || null;
          transEndDate = est.transitionEndDate || est.transition_end_date || null;
        }
      } catch (e) {
        console.warn('[loadFsData] getEstimationById threw:', e && (e.message || e));
      }
      console.log('[loadFsData] startDate=', startDate, 'transEndDate=', transEndDate);
      if (!startDate) { console.warn('[loadFsData] no startDate — aborting'); return; }

      /* 3. Load all monthly P&L rows from existing :id/pnl endpoint */
      console.log('[loadFsData] calling getPnl...');
      try {
        var pnlResp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getPnl',
          uriParams: { id: estimationId }
        });
        console.log('[loadFsData] getPnl resp ok=', pnlResp && pnlResp.ok, 'status=', pnlResp && pnlResp.status);
        if (!pnlResp.ok) throw new Error('HTTP ' + pnlResp.status);

        var raw  = pnlResp.body || {};
        var rows = Array.isArray(raw.items) ? raw.items : (Array.isArray(raw) ? raw : []);
        console.log('[loadFsData] getPnl rows=', rows.length);
        if (rows.length === 0) { console.warn('[loadFsData] no P&L rows — pnl_monthly empty'); return; }

        /* 4. Tag each row with its year_index */
        rows.forEach(function(r) {
          r._yidx = getYearIndex(
            Number(r.period_year), Number(r.period_month),
            startDate, transEndDate
          );
        });

        /* 5. Collect distinct year groups in ascending order */
        var seen = {}, yidxList = [];
        rows.forEach(function(r) {
          if (!seen[r._yidx]) { seen[r._yidx] = true; yidxList.push(r._yidx); }
        });
        yidxList.sort(function(a, b) { return a - b; });

        /* 6. Aggregate each year group */
        function aggregate(yidx) {
          var g = { year_index: yidx, month_count: 0, _hcSum: 0 };
          FIELDS.forEach(function(f) { g[f[1]] = 0; });
          rows.forEach(function(r) {
            if (r._yidx !== yidx) return;
            g.month_count++;
            g._hcSum += Number(r.headcount_total) || 0;
            FIELDS.forEach(function(f) { g[f[1]] += Number(r[f[1]]) || 0; });
          });
          g.head_count = g.month_count > 0 ? Math.round(g._hcSum / g.month_count * 100) / 100 : 0;
          return g;
        }
        var groups = yidxList.map(aggregate);

        /* 7. Build pnl[key] = [total, group0, group1, ...] */
        var totals = {};
        FIELDS.forEach(function(f) {
          totals[f[1]] = groups.reduce(function(s, g) { return s + g[f[1]]; }, 0);
        });

        var hcMon  = groups.reduce(function(s, g) { return s + g.head_count * g.month_count; }, 0);
        var monCnt = groups.reduce(function(s, g) { return s + g.month_count; }, 0);

        var pnl = { headCount: [monCnt > 0 ? Math.round(hcMon / monCnt * 100) / 100 : 0] };
        groups.forEach(function(g) { pnl.headCount.push(g.head_count); });

        FIELDS.forEach(function(f) {
          var key = f[0], col = f[1];
          pnl[key] = [Math.round(totals[col] * 100) / 100];
          groups.forEach(function(g) { pnl[key].push(g[col]); });
        });

        /* 8. Derived percentages */
        function pct(num, denom) { return denom !== 0 ? Math.round(num / denom * 10000) / 100 : 0; }
        pnl.directGrossMarginPct = [pct(pnl.directGrossMargin[0], pnl.netRevenue[0])];
        pnl.grossMarginPct       = [pct(pnl.grossMargin[0],       pnl.netRevenue[0])];
        pnl.operatingMarginPct   = [pct(pnl.operatingMargin[0],   pnl.netRevenue[0])];
        groups.forEach(function(g) {
          var nr = g.net_revenue;
          pnl.directGrossMarginPct.push(pct(g.direct_gm,       nr));
          pnl.grossMarginPct.push(      pct(g.gross_margin,     nr));
          pnl.operatingMarginPct.push(  pct(g.operating_margin, nr));
        });

        /* 9. Derived rate metrics */
        function rate(num, hrs) { return hrs > 0 ? Math.round(num / hrs * 100) / 100 : 0; }
        var tBH = pnl.billedHours[0],     tWH = pnl.workingHours[0];
        var tGR = pnl.grossRevenue[0],    tNR = pnl.netRevenue[0];
        var tDC = pnl.totalDirectCosts[0], tRC = pnl.resourceCosts[0];
        pnl.grossBillRate     = [rate(tGR, tBH)];
        pnl.netBillRate       = [rate(tNR, tBH)];
        pnl.totalDirectCostWH = [rate(tDC, tWH)];
        pnl.totalDirectCostBH = [rate(tDC, tBH)];
        pnl.laborCostWH       = [rate(tRC, tWH)];
        pnl.laborCostBH       = [rate(tRC, tBH)];
        groups.forEach(function(g) {
          var bh = g.billed_hrs, wh = g.working_hrs;
          pnl.grossBillRate.push(    rate(g.gross_revenue,    bh));
          pnl.netBillRate.push(      rate(g.net_revenue,      bh));
          pnl.totalDirectCostWH.push(rate(g.total_direct_cost, wh));
          pnl.totalDirectCostBH.push(rate(g.total_direct_cost, bh));
          pnl.laborCostWH.push(      rate(g.resource_cost,    wh));
          pnl.laborCostBH.push(      rate(g.resource_cost,    bh));
        });

        /* 10. Inject into page module and trigger KO re-render */
        $page.functions.setYoyData(pnl);
        $page.variables.pnlVersion = ($page.variables.pnlVersion || 0) + 1;

        /* 11. Update KPI cards */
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
