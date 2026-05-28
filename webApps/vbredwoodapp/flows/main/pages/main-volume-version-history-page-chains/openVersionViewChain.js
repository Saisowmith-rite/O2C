/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openVersionViewChain extends ActionChain {

    async run(context, { historyId } = {}) {
      const { $page } = context;

      if (!historyId) return;

      var rows = $page.variables.historyADP.data || [];
      var row = null;
      for (var i = 0; i < rows.length; i++) {
        if (Number(rows[i].history_id) === Number(historyId)) { row = rows[i]; break; }
      }

      var snap = (row && row.snapshot_json) || {};
      if (typeof snap === 'string') {
        try { snap = JSON.parse(snap); } catch (e) { snap = {}; }
      }
      var revenueModel = snap.revenueModel || 'Volume';

      var targetPage = revenueModel === 'Labor / T&M'
        ? 'main-rc-tm-version-view'
        : 'main-volume-version-view';

      await Actions.navigateToPage(context, {
        page: targetPage,
        params: {
          rateCardId:     $page.variables.rateCardId,
          rateCardNumber: $page.variables.rateCardNumber || '',
          historyId:      historyId
        }
      });
    }
  }

  return openVersionViewChain;
});
