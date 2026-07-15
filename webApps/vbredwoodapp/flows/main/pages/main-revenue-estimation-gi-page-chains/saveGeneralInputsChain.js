/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveGeneralInputsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isSaving = true;

      try {
        var vals = $page.variables.gi_values || {};
        /* Applicable countries are captured per country-specific row
         * (gi_annualRateDiscountCountries / gi_contractorColaCountries), but the
         * general-inputs/save endpoint only persists the % factors below.
         * Persisting country scope would use the country-cola/save endpoint. */
        var annualRateDiscountCountries = Array.isArray($page.variables.gi_annualRateDiscountCountries)
          ? $page.variables.gi_annualRateDiscountCountries
          : [];
        var contractorColaCountries = Array.isArray($page.variables.gi_contractorColaCountries)
          ? $page.variables.gi_contractorColaCountries
          : [];

        /* gi_values arrays use index 0 = Year 0 (transition), 1 = Year 1, etc.
         * Only include Year 0 when it exists; always end at 1 + gi_yearCount. */
        var startIdx = $page.variables.gi_hasYear0 ? 0 : 1;
        var endIdx   = 1 + ($page.variables.gi_yearCount || 1);

        function val(arr, i) {
          return (Array.isArray(arr) ? (arr[i] || 0) : 0);
        }

        /* ORDS saveGeneralInputs expects: { rows: [{ yearIndex, travelPct, ... }] } */
        var rows = [];
        for (var i = startIdx; i < endIdx; i++) {
          rows.push({
            yearIndex:         i,
            travelPct:         val(vals.travel,        i),
            contingencyPct:    val(vals.contingency,   i),
            commissionsPct:    val(vals.commissions,   i),
            innovationFundPct: val(vals.innovFund,     i),
            mgmtOverheadsPct:  val(vals.mgmtOverheads, i),
            sgaCostsPct:       val(vals.sgaCosts,      i)
          });
        }

        var body = { user: 'system', rows: rows };

        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveGeneralInputs',
          uriParams: { id: estimationId },
          body: body
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: 'General inputs saved successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        /* Recompute P&L and refresh KPI cards */
        var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
        try {
          await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ actor: 'VBCS' })
          });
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
          summary: 'Error',
          message: err.message || 'Failed to save general inputs.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isSaving = false;
      }
    }
  }

  return saveGeneralInputsChain;
});
