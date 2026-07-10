/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

  class saveManualChain extends ActionChain {

    /* "No — Adjust Manually" path.
       Labour rates ARE discounted automatically here too — calls the same
       POST :id/apply-discount endpoint as "Yes — Apply Uniformly" (RC Labour
       Lines + RLS bill rates only; Milestone amounts / RC Estimated Revenue
       are never touched by that endpoint — they're the fixed reconciliation
       target, same reasoning as Volume Revenue for the Volume model). Gross
       Revenue and Margin recompute immediately from the discounted rates.
       What's "manual" is the target side: the user is routed to the Rate
       Card and must update Milestones + Estimated Revenue by hand to match
       the new Gross Revenue before submitting — this endpoint does not do
       that automatically, on purpose (it's a contractual figure). */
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
          try { errJson = await resp.json(); } catch (e) { errJson = null; }
          throw new Error((errJson && errJson.error) || 'HTTP ' + resp.status);
        }

        var result = await resp.json();

        $page.variables.discountApplied = true;
        $page.variables.adjustmentSaved = false;

        // Update KPI cards immediately — gross revenue now equals the target
        var arNum = Number(ar);
        $page.variables.grossRevenue   = arNum;
        $page.variables.grossMarginPct = arNum > 0
          ? Math.round(((arNum - ($page.variables.totalCost || 0)) / arNum) * 10000) / 100
          : 0;

        if (result && result.newRcId) {
          // Keep rateCardId in sync so goToRateCardChain opens the new version
          $page.variables.rateCardId = result.newRcId;
        }

        var model = $page.variables.revenueModel || '';
        var targetLabel = (model === 'Capacity' || model === 'Milestone')
          ? 'Milestones and Estimated Revenue'
          : 'the Rate Card';
        await Actions.fireNotificationEvent(context, {
          summary: 'Labour Rates Discounted',
          message: discountPct.toFixed(2) + '% discount applied to RC labour rates and RLS bill rates. Gross Revenue is now ' +
                   $page.functions.formatCurrency(arNum, $page.variables.currencyCode) + '. ' +
                   'Update ' + targetLabel + ' to match this figure, then submit.',
          type: 'confirmation', displayMode: 'transient'
        });

        // Reset the Adjust Revenue inputs — same as the uniform-apply path.
        $page.variables.adjustedRevenue = null;
        $page.variables.discountApplied = false;

        /* Route to the Revenue Model Definition (rate card detail) so the user
           can reconcile Milestones / Estimated Revenue against the new figure. */
        await Actions.callChain(context, { chain: 'goToRateCardChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Error',
          message: (err && err.message) || 'Failed to apply discount.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveManualChain;
});
