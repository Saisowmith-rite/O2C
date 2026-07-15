/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  function num(v) { return (v == null || v === '') ? 0 : (isNaN(Number(v)) ? 0 : Number(v)); }

  /**
   * Persists the Volume Revenue tab's per-line ACTUAL VOLUME (and the previewed
   * actual/estimated revenue) for a Volume accrual via ORDS
   * (POST accruals/:id/vol-actuals, bulk upsert). Called from adSaveDraftChain
   * for the Volume model so the PM's entered actuals survive Save Draft / reload.
   */
  class saveVolActualsChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var accrualId = $page.variables.ad_accrualId;
      var rows = $page.variables.volGenRows || [];

      // Only lines with a resolved rate-card line id can be keyed/persisted.
      var items = rows
        .filter(function (r) { return r.line_id != null; })
        .map(function (r) {
          return {
            rateCardLineId:    Number(r.line_id),
            itemName:          r.item_name || '',
            actualVolume:      num(r.actual_vol),
            actualRevenue:     num(r.computed_rev),
            estimatedVolume:   num(r.estimated_vol),
            estimatedRevenue:  num(r.est_rev)
          };
        });

      if (accrualId == null || !items.length) return;

      var ORDS_BASE = $application.variables.ordsBaseUrl;
      var resp = await fetch(ORDS_BASE + '/oc/accrual/accruals/' + accrualId + '/vol-actuals', {
        method: 'POST', credentials: 'include',
        headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
        body: JSON.stringify({ items: items, updatedBy: actor })
      });
      if (!resp.ok) {
        var msg = 'HTTP ' + resp.status;
        try { var b = await resp.json(); if (b && b.error) msg = b.error; } catch (e) { /* ignore */ }
        throw new Error(msg);
      }
    }
  }

  return saveVolActualsChain;
});
