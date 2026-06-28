/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadAdjustChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;
      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getAdjustRevenue',
          uriParams: { id: estimationId }
        });
        if (resp && (resp.ok || resp.status === 304)) {
          var body = resp.body || {};
          if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = {}; } }
          var row = (Array.isArray(body.items) && body.items.length) ? body.items[0] : body;
          if (row && row.adjusted_revenue != null && row.adjusted_revenue !== '') {
            $page.variables.adjustedRevenue = Number(row.adjusted_revenue);
          }
          $page.variables.discountApplied    = !!(row && (row.apply_uniformly === 'Y' || row.apply_uniformly === true));
          $page.variables.adjustmentSaved    = !!(row && row.adjusted_revenue != null && row.adjusted_revenue !== '');
        }
      } catch (e) {
        /* No saved adjustment yet — non-fatal */
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadAdjustChain;
});
