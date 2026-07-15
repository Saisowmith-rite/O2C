/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadGeneralInputsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getGeneralInputs',
          uriParams: { id: estimationId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var raw  = response.body || {};
        /* collection_feed wraps rows in items[]; reshape into per-field arrays */
        var rows = Array.isArray(raw.items) ? raw.items : (Array.isArray(raw) ? raw : []);
        rows.sort(function(a, b) { return (a.year_index || 0) - (b.year_index || 0); });

        if (rows.length === 0) return;   /* nothing saved yet — leave defaults */

        var COL_MAP = {
          travel:        'travel_pct',
          contingency:   'contingency_pct',
          commissions:   'commissions_pct',
          innovFund:     'innovation_fund_pct',
          mgmtOverheads: 'mgmt_overheads_pct',
          sgaCosts:      'sga_costs_pct'
        };

        /* Build a fresh plain object — do NOT clone the existing observable */
        var vals = {
          travel:             [0,0,0,0,0,0],
          contingency:        [0,0,0,0,0,0],
          commissions:        [0,0,0,0,0,0],
          innovFund:          [0,0,0,0,0,0],
          mgmtOverheads:      [0,0,0,0,0,0],
          sgaCosts:           [0,0,0,0,0,0],
          annualRateDiscount: [0,0,0,0,0,0],
          contractorCOLA:     [0,0,0,0,0,0]
        };

        rows.forEach(function(r) {
          var yi = Number(r.year_index) || 0;
          if (yi >= 0 && yi <= 5) {
            Object.keys(COL_MAP).forEach(function(f) {
              vals[f][yi] = Number(r[COL_MAP[f]]) || 0;
            });
          }
        });

        $page.variables.gi_values = vals;

      } catch (err) {
        console.error('[loadGeneralInputs] failed:', err && (err.message || err));
      }
    }
  }

  return loadGeneralInputsChain;
});
