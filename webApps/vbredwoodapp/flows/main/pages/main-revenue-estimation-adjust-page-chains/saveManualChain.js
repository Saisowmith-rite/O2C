/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveManualChain extends ActionChain {

    /* "No — Adjust Manually" path.
       Stores adjustedRevenue target with discountPct=0 and applyUniformly='N'.
       compute_pnl applies zero discount so gross revenue stays unchanged.
       The user manually adjusts role bill rates until gross revenue reaches the target.
       Submission is blocked until adjusted_revenue == gross_revenue (PNL-computed). */
    async run(context) {
      const { $page, $application } = context;

      try { document.getElementById('uniformDiscountDialog').close(); } catch (e) {}

      var estimationId = $page.variables.estimationId;
      var ar = $page.variables.adjustedRevenue;
      if (!estimationId || ar == null || ar === '' || Number(ar) <= 0) return;

      var user = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS';

      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveAdjustRevenue',
          uriParams: { id: estimationId },
          body: { adjustedRevenue: Number(ar), discountPct: 0, applyUniformly: 'N', user: user }
        });
        if (!resp.ok && resp.status !== 304) throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);

        $page.variables.discountApplied = false;
        $page.variables.adjustmentSaved = true;

        // Clear the Adjust Revenue inputs back to the empty reference state, same
        // as the uniform-apply path (the target is saved server-side; the user
        // now adjusts rates on the Rate Card). The toast keeps the saved amount.
        $page.variables.adjustedRevenue = null;

        await Actions.fireNotificationEvent(context, {
          summary: 'Revenue Target Saved',
          message: 'Target of ' + $page.functions.formatCurrency(Number(ar), $page.variables.currencyCode) +
                   ' saved. Adjust role bill rates in the Revenue Model Definition until gross revenue matches, then submit.',
          type: 'confirmation', displayMode: 'transient'
        });

        /* Route to the Revenue Model Definition (rate card detail) so the user can
           manually adjust the role bill rates to reach the saved target. */
        await Actions.callChain(context, { chain: 'goToRateCardChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Error',
          message: (err && err.message) || 'Failed to save revenue target.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveManualChain;
});
