/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';

  class applyDiscountChain extends ActionChain {

    /* "Yes — Apply Uniformly" path.
       Calls POST :id/apply-discount which atomically:
         1. Reduces RC labour line rates (uom_bill_rate, bill_rate_per_hour)
         2. Reduces RLS bill_rate_per_hr for all active lines
         3. For Capacity/Milestone: reduces RC milestone fixed_amount + updates estimated_revenue
         4. Sets discount_pct=0 in oc_est_adjust_revenue (discount is baked into rates)
         5. Calls pkg_estimation.compute_pnl to recompute gross revenue
       RLS and RC page will show updated rates on next load. */
    async run(context) {
      const { $page, $application } = context;

      try { document.getElementById('uniformDiscountDialog').close(); } catch (e) {}

      var estimationId = $page.variables.estimationId;
      var ar = $page.variables.adjustedRevenue;
      if (!estimationId || ar == null || ar === '' || Number(ar) <= 0) return;

      var user = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS';
      var gr = $page.variables.grossRevenue || 0;
      var discountPct = (gr > 0 && Number(ar) > 0)
        ? parseFloat(((gr - Number(ar)) / gr * 100).toFixed(3))
        : 0;

      try {
        var resp = await fetch(
          ORDS_BASE + '/oc/estimations/' + estimationId + '/apply-discount',
          {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ discountPct: discountPct, adjustedRevenue: Number(ar), user: user })
          }
        );

        if (!resp.ok) {
          var errJson;
          try { errJson = await resp.json(); } catch(e) { errJson = null; }
          throw new Error((errJson && errJson.error) || 'HTTP ' + resp.status);
        }

        $page.variables.discountApplied = true;
        $page.variables.adjustmentSaved = true;

        // Update KPI cards immediately — gross revenue now equals adjusted revenue
        var arNum = Number(ar);
        $page.variables.grossRevenue   = arNum;
        $page.variables.grossMarginPct = arNum > 0
          ? Math.round(((arNum - ($page.variables.totalCost || 0)) / arNum) * 10000) / 100
          : 0;

        var msg = discountPct.toFixed(2) + '% discount applied. RC labour rates, RLS bill rates';
        var model = $page.variables.revenueModel || '';
        if (model === 'Capacity' || model === 'Milestone') {
          msg += ', and milestone amounts';
        }
        msg += ' updated. PNL recomputed.';

        await Actions.fireNotificationEvent(context, {
          summary: 'Discount Applied',
          message: msg,
          type: 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Apply Error',
          message: (err && err.message) || 'Failed to apply discount.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return applyDiscountChain;
});
