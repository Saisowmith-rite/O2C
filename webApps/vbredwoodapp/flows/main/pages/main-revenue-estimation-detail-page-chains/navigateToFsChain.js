/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToFsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId     = $page.variables.estimationId;
      if (!estimationId) return;

      var estimationNumber = ($page.variables.estimation && $page.variables.estimation.estimation_number) || '';
      var estimationStatus = ($page.variables.estimation && $page.variables.estimation.status)            || '';
      var currencyCode     = ($page.variables.estimation && $page.variables.estimation.currency_code)     || 'INR';

      /* Seed KPI values from what is already in memory */
      var totalCost      = $page.variables.estTotalCost      || 0;
      var grossRevenue   = $page.variables.estGrossRevenue   || 0;
      var grossMarginPct = $page.variables.estGrossMarginPct || 0;

      /* 1. Trigger P&L recompute so oc_est_pnl_monthly reflects current RLS/GI data */
      try {
        await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveEstimation',
          uriParams: { id: estimationId },
          body: { user: 'system' }
        });
      } catch (e) {
        console.warn('[navigateToFs] saveEstimation failed:', e && e.message);
      }

      /* 2. Re-fetch pnlTotals so KPI cards on the FS page show fresh numbers */
      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getEstimationById',
          uriParams: { id: estimationId }
        });

        if (resp.ok) {
          var rawBody = resp.body || {};
          if (typeof rawBody === 'string') {
            try { rawBody = JSON.parse(rawBody); } catch (_) { rawBody = {}; }
          }
          var src = (Array.isArray(rawBody.items) && rawBody.items.length > 0) ? rawBody.items[0] : rawBody;
          var pnl = src.pnlTotals || {};
          if (pnl.totalCost      != null) totalCost      = pnl.totalCost;
          if (pnl.grossRevenue   != null) grossRevenue   = pnl.grossRevenue;
          if (pnl.grossMarginPct != null) grossMarginPct = pnl.grossMarginPct;
        }
      } catch (e) {
        console.warn('[navigateToFs] re-fetch failed:', e && e.message);
      }

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-financial-summary',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber,
          estimationStatus: estimationStatus,
          totalCost:        totalCost,
          grossRevenue:     grossRevenue,
          grossMarginPct:   grossMarginPct,
          currencyCode:     currencyCode
        }
      });
    }
  }

  return navigateToFsChain;
});
