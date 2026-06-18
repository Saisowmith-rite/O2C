/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /*
   * ORDS base URL — must match services/catalog.json backends/oc_estimation server URL.
   * Actions.callRest can only resolve endpoints registered in the VBCS design-time catalog
   * (i.e. added via the designer). getPnl and saveEstimation were added manually to
   * service.json which is not served from webApps/vbredwoodapp/, so they are unreachable
   * via Actions.callRest. We use native fetch with the catalog base URL instead.
   */
  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';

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

      /*
       * Step 1: Load estimation header via Actions.callRest (getEstimationById IS registered
       * in the VBCS design-time catalog so it resolves correctly).
       *
       * NOTE: PL/SQL ORDS handlers set Content-Type: text/html — VBCS does NOT auto-parse
       * the body as JSON. We must parse it manually.
       */
      var startDate = null, transEndDate = null;
      try {
        var estResp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getEstimationById',
          uriParams: { id: estimationId }
        });
        if (estResp.ok) {
          var rawBody = estResp.body;
          var est = (typeof rawBody === 'string') ? JSON.parse(rawBody) : (rawBody || {});
          startDate    = est.startDate    || null;
          transEndDate = est.transitionEndDate || null;
          $page.variables.revenueModel = est.model || est.revenue_model || '';
        }
      } catch (e) {
        console.warn('[loadFsData] getEstimationById failed:', e && (e.message || e));
      }

      if (!startDate) {
        console.warn('[loadFsData] no startDate — aborting');
        return;
      }

      /*
       * Step 2: Trigger P&L recompute via native fetch POST to /save.
       * saveEstimation is NOT in the design-time catalog — use native fetch.
       * This populates oc_est_pnl_monthly so the subsequent GET returns real rows.
       */
      try {
        await fetch(
          ORDS_BASE + '/oc/estimations/' + estimationId + '/save',
          {
            method: 'POST',
            credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ actor: 'VBCS', comments: '' })
          }
        );
      } catch (saveErr) {
        console.warn('[loadFsData] save failed (non-fatal):', saveErr && (saveErr.message || saveErr));
      }

      /*
       * Step 3: Load all monthly P&L rows via native fetch.
       * getPnl is NOT in the VBCS design-time catalog (added manually to service.json),
       * so Actions.callRest cannot resolve it. Use fetch directly with the catalog base URL.
       */
      try {
        var pnlResp = await fetch(
          ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl',
          { credentials: 'include', headers: { 'Accept': 'application/json' } }
        );
        if (!pnlResp.ok) throw new Error('HTTP ' + pnlResp.status);

        var raw  = await pnlResp.json();
        var rows = Array.isArray(raw.items) ? raw.items : (Array.isArray(raw) ? raw : []);
        console.log('[loadFsData] getPnl rows=', rows.length);
        if (rows.length === 0) { console.warn('[loadFsData] no P&L rows'); return; }

        /* Step 4: Tag each row with its year_index */
        rows.forEach(function(r) {
          r._yidx = getYearIndex(
            Number(r.period_year), Number(r.period_month),
            startDate, transEndDate
          );
        });

        /* Step 4: Collect distinct year groups in ascending order */
        var seen = {}, yidxList = [];
        rows.forEach(function(r) {
          if (!seen[r._yidx]) { seen[r._yidx] = true; yidxList.push(r._yidx); }
        });
        yidxList.sort(function(a, b) { return a - b; });

        /* Step 5: Aggregate each year group */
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

        /* Step 6: Build pnl[key] = [total, group0, group1, ...] */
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

        /* Step 7: Derived percentages */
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

        /* Step 8: Derived rate metrics (per billed/working hour) */
        function rate(num, hrs) { return hrs > 0 ? Math.round(num / hrs * 100) / 100 : 0; }
        var tBH = pnl.billedHours[0],      tWH = pnl.workingHours[0];
        var tGR = pnl.grossRevenue[0],     tNR = pnl.netRevenue[0];
        var tDC = pnl.totalDirectCosts[0], tRC = pnl.resourceCosts[0];
        pnl.grossBillRate     = [rate(tGR, tBH)];
        pnl.netBillRate       = [rate(tNR, tBH)];
        pnl.totalDirectCostWH = [rate(tDC, tWH)];
        pnl.totalDirectCostBH = [rate(tDC, tBH)];
        pnl.laborCostWH       = [rate(tRC, tWH)];
        pnl.laborCostBH       = [rate(tRC, tBH)];
        groups.forEach(function(g) {
          var bh = g.billed_hrs, wh = g.working_hrs;
          pnl.grossBillRate.push(    rate(g.gross_revenue,     bh));
          pnl.netBillRate.push(      rate(g.net_revenue,       bh));
          pnl.totalDirectCostWH.push(rate(g.total_direct_cost, wh));
          pnl.totalDirectCostBH.push(rate(g.total_direct_cost, bh));
          pnl.laborCostWH.push(      rate(g.resource_cost,     wh));
          pnl.laborCostBH.push(      rate(g.resource_cost,     bh));
        });

        /* Step 8c: Per-month actual P&L lookup for dynamic MoM/CY columns.
         * Each PNL row is one calendar month — store values keyed by 'year_month'. */
        var MN = ['','JAN','FEB','MAR','APR','MAY','JUN','JUL','AUG','SEP','OCT','NOV','DEC'];
        var momMonthList = [];
        var monthlyPnl  = {};
        rows.forEach(function(r) {
          var py = Number(r.period_year), pm = Number(r.period_month);
          var ym = py + '_' + pm;
          if (!monthlyPnl[ym]) {
            momMonthList.push({ label: MN[pm] + ' ' + String(py).slice(2), ym: ym });
            monthlyPnl[ym] = { headCount: 0 };
            FIELDS.forEach(function(f) { monthlyPnl[ym][f[0]] = 0; });
          }
          monthlyPnl[ym].headCount = Number(r.headcount_total) || 0;
          FIELDS.forEach(function(f) { monthlyPnl[ym][f[0]] = Number(r[f[1]]) || 0; });
        });
        momMonthList.sort(function(a, b) {
          var ap = a.ym.split('_'), bp = b.ym.split('_');
          return (Number(ap[0]) * 12 + Number(ap[1])) - (Number(bp[0]) * 12 + Number(bp[1]));
        });
        pnl._monthlyPnl   = monthlyPnl;
        pnl._momMonthList = momMonthList;

        /* CY year list for dynamic Calendar Year columns */
        var distinctYears = [];
        var seenYears = {};
        rows.forEach(function(r) {
          var y = String(Number(r.period_year));
          if (!seenYears[y]) { seenYears[y] = true; distinctYears.push(y); }
        });
        distinctYears.sort();
        var cyYearList = distinctYears.map(function(y) {
          return { label: 'CY ' + y, year: y };
        });
        pnl._cyYearList = cyYearList;

        /* Build per-calendar-year aggregates for CY tab */
        var cyData = {};
        distinctYears.forEach(function(y) {
          var yearRows = rows.filter(function(r) { return String(Number(r.period_year)) === y; });
          var agg = { headCount: 0, billedHours: 0, workingHours: 0 };
          FIELDS.forEach(function(f) { agg[f[0]] = 0; });
          var hcSum = 0, mc = 0;
          yearRows.forEach(function(r) {
            mc++;
            hcSum += Number(r.headcount_total) || 0;
            FIELDS.forEach(function(f) { agg[f[0]] += Number(r[f[1]]) || 0; });
          });
          agg.headCount = mc > 0 ? Math.round(hcSum / mc * 100) / 100 : 0;
          cyData[y] = agg;
        });
        pnl._cyData = cyData;

        /* Update yearOptions dropdown */
        var yearOptData = [{ value: 'all', label: 'All Years' }];
        distinctYears.forEach(function(y) { yearOptData.push({ value: y, label: y }); });
        $page.variables.yearOptions.data = yearOptData;

        /* Step 9: Inject into page module and trigger KO re-render.
         * Pass the estimation's rate card currency so _money/_convert know
         * whether the pnl values are in USD or INR.
         * Also pass actual month counts per year group so mom() divides correctly
         * instead of using hardcoded /3 and /9. */
        pnl._groupMonths    = groups.map(function(g) { return g.month_count; });
        pnl._hasTransition  = !!(transEndDate);
        $page.functions.setYoyData(pnl, $page.variables.currencyCode || 'INR');
        $page.variables.pnlVersion = ($page.variables.pnlVersion || 0) + 1;

        /* Step 10: Update KPI cards */
        $page.variables.totalCost      = pnl.totalCosts[0];
        $page.variables.grossRevenue   = pnl.grossRevenue[0];
        $page.variables.grossMarginPct = pnl.grossMarginPct[0];

        console.log('[loadFsData] done — totalCost=', pnl.totalCosts[0], 'grossRevenue=', pnl.grossRevenue[0]);

      } catch (err) {
        console.error('[loadFsData] failed:', err && (err.message || err));
      }
    }
  }

  return loadFsDataChain;
});
