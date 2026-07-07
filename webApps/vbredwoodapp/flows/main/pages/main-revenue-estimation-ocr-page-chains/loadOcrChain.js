/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadOcrChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/getOtherCosts',
          uriParams: { id: estimationId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var body = response.body || {};
        if (typeof body === 'string') {
          try { body = JSON.parse(body); } catch(e) { body = {}; }
        }
        var items = Array.isArray(body.items) ? body.items
                  : Array.isArray(body)        ? body
                  : [];

        /*
         * Normalise items so that:
         *  - ocr_id        is always present (may come back as cost_id from
         *                  older handler versions)
         *  - cost_type     is always a string (old handler returned cost_type_name)
         *  - total_amount  defaults to 0
         *  - monthly_amounts is always an object (new handler returns it;
         *                  old handler may omit it — default to {})
         */
        items = items.map(function(item) {
          return {
            ocr_id:          item.ocr_id          || item.cost_id     || null,
            category:        item.category                            || '',
            cost_type:       item.cost_type        || item.cost_type_name || '',
            vendor_name:     item.vendor_name                         || '',
            description:     item.description                         || '',
            total_amount:    item.total_amount     != null ? Number(item.total_amount) : 0,
            monthly_amounts: item.monthly_amounts  || {}
          };
        });

        $page.variables.ocrADP.data = items;

        /* Refresh KPI cards from oc_est_pnl_monthly */
        try {
          var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
          var pnlResp = await fetch(
            ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl',
            { credentials: 'include', headers: { 'Accept': 'application/json' } }
          );
          if (pnlResp.ok) {
            var pnlJson = await pnlResp.json();
            var pnlRows = Array.isArray(pnlJson.items) ? pnlJson.items : [];
            if (pnlRows.length > 0) {
              var grev  = Math.round(pnlRows.reduce(function(s,r) { return s + (Number(r.gross_revenue)||0); }, 0) * 100) / 100;
              var tcost = Math.round(pnlRows.reduce(function(s,r) { return s + (Number(r.total_cost)   ||0); }, 0) * 100) / 100;
              var gm    = Math.round(pnlRows.reduce(function(s,r) { return s + (Number(r.gross_margin) ||0); }, 0) * 100) / 100;
              $page.variables.totalCost      = tcost;
              $page.variables.grossRevenue   = grev;
              $page.variables.grossMarginPct = grev !== 0 ? Math.round((gm / grev) * 10000) / 100 : 0;
            }
          }
        } catch(pnlErr) { /* non-fatal */ }

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: err.message || 'Failed to load Other Cost and Revenue.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadOcrChain;
});
