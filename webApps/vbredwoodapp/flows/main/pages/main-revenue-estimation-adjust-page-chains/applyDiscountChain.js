/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyDiscountChain extends ActionChain {

    /* "Yes — Apply Uniformly" path.
       Stores discount_pct + applyUniformly='Y' in oc_est_adjust_revenue.
       compute_pnl then applies the discount automatically: net_rev = gross * (1 - pct/100).
       The gross revenue displayed on the estimation will equal the adjusted revenue target
       after the next PNL recompute (triggered on estimation detail page load). */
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
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveAdjustRevenue',
          uriParams: { id: estimationId },
          body: { adjustedRevenue: Number(ar), discountPct: discountPct, applyUniformly: 'Y', user: user }
        });
        if (!resp.ok && resp.status !== 304) throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);

        $page.variables.discountApplied = true;
        $page.variables.adjustmentSaved = true;

        var msg = discountPct.toFixed(2) + '% discount applied uniformly to all role bill rates.';
        var model = $page.variables.revenueModel || '';
        if (model === 'Capacity' || model === 'Milestone') {
          msg += ' Also update the Rate Card milestone amounts to total ' +
                 $page.functions.formatCurrency(Number(ar), $page.variables.currencyCode) +
                 ' before submitting.';
        }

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
