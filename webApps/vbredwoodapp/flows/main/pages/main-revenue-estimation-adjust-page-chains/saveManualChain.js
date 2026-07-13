/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

  class saveManualChain extends ActionChain {

    /* "Adjust Manually" path — no discount is applied automatically here.
       Only the target is recorded (discountPct=0, applyUniformly='N') for the
       later Submit-time reconciliation check. The user goes to the Rate Card
       and edits labour bill rates at their own discretion (not a uniform %).
       Saving the Rate Card already flows those rates into this estimation's
       Resource Loading automatically (saveRateCardChain -> sync-rls-bill-rates,
       12_ords_rc_sync_rls_bill_rates.sql), and returning to the Estimation
       recomputes Gross Revenue from the updated rates (loadEstimationDetailChain).
       The user must then also manually update Milestones / Estimated Revenue
       on the Rate Card to match the new Gross Revenue, before submitting. */
    async run(context) {
      const { $page, $application } = context;

      try { document.getElementById('uniformDiscountDialog').close(); } catch (e) {}

      var estimationId = $page.variables.estimationId;
      var ar = $page.variables.adjustedRevenue;
      if (!estimationId || ar == null || ar === '' || Number(ar) <= 0) return;

      var user = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS';

      try {
        /* Actions.callRest cannot reliably resolve this endpoint — it's only
           registered in services/oc_estimation/service.json, not synced into
           the VBCS design-time catalog (same issue worked around for getPnl,
           saveEstimation, apply-discount elsewhere in this app). Use fetch
           directly against the ORDS base instead. */
        var resp = await fetch(
          ORDS_BASE + '/oc/estimations/' + estimationId + '/adjust-revenue/save',
          {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ adjustedRevenue: Number(ar), discountPct: 0, applyUniformly: 'N', user: user })
          }
        );

        if (!resp.ok) {
          var errJson;
          try { errJson = await resp.json(); } catch (e) { errJson = null; }
          throw new Error((errJson && errJson.error) || 'HTTP ' + resp.status);
        }

        $page.variables.discountApplied = false;
        $page.variables.adjustmentSaved = true;

        var arNum = Number(ar);
        var model = $page.variables.revenueModel || '';
        var targetLabel = (model === 'Capacity' || model === 'Milestone')
          ? 'Milestones and Estimated Revenue'
          : 'the Rate Card';

        await Actions.fireNotificationEvent(context, {
          summary: 'Revenue Target Saved',
          message: 'Target of ' + $page.functions.formatCurrency(arNum, $page.variables.currencyCode) +
                    ' saved. Adjust labour bill rates in the Rate Card as needed — changes flow into this ' +
                    "estimation's Resource Loading automatically when you save the Rate Card and return here. " +
                    'Also update ' + targetLabel + ' to match, then submit.',
          type: 'confirmation', displayMode: 'transient'
        });

        // Clear the input back to the empty reference state — the target is
        // saved server-side; the user now adjusts rates on the Rate Card.
        $page.variables.adjustedRevenue = null;

        /* Route to the Revenue Model Definition (rate card detail) so the user
           can manually adjust the role bill rates to reach the saved target. */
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
