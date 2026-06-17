/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class recalcCorpRatesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec = $page.variables.newRateRecord;
      var costMonth = parseFloat(rec.cost_per_month) || 0;
      var marginPct = parseFloat(rec.margin_pct) || 0;

      if (costMonth > 0) {
        // 21 working days × 8 hours = 168 hrs/month
        var costHr = Math.round((costMonth / 168) * 10000) / 10000;
        var revHr  = Math.round(costHr * (1 + marginPct / 100) * 10000) / 10000;

        $page.variables.newRateRecord = Object.assign({}, rec, {
          cost_per_hr:         costHr,
          revenue_rate_per_hr: revHr
        });
      } else {
        $page.variables.newRateRecord = Object.assign({}, rec, {
          cost_per_hr:         null,
          revenue_rate_per_hr: null
        });
      }
    }
  }

  return recalcCorpRatesChain;
});
