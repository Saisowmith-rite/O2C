/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

  class applyDiscountChain extends ActionChain {

    /* "Yes — Apply Uniformly" path.
       Calls POST :id/apply-discount (v2) which atomically:
         Volume model:
           1. RC versioning — clones RC if status is PendingL1/L2/Approved;
              re-links estimation + est vol lines to new Draft RC
           2. Vol line rates are NOT touched — Volume Revenue is the fixed
              reconciliation target that Labor Revenue must be adjusted
              down to meet; discounting it too would move the target.
         All models:
           3. Reduces RC labour line rates (uom_bill_rate, bill_rate_per_hour)
           4. Reduces RLS bill_rate_per_hr for all active lines — flows into
              the Estimation's Resource Loading so Labor Revenue recomputes
              against the discounted rates
         Capacity / Milestone:
           5. Milestone fixed_amount is NOT touched — the Milestone total is
              the fixed reconciliation target, same reasoning as Volume above
         All:
           6. Sets discount_pct=0 in oc_est_adjust_revenue (discount baked into rates)
           7. Calls pkg_estimation.save_estimation to recompute PNL
       Response: { status, rlsRows, labourLineRows, milestoneRows,
                   volLineRows, newRcId, newRcVersion }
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

        var result = await resp.json();

        $page.variables.discountApplied = true;
        $page.variables.adjustmentSaved = true;

        // Update KPI cards immediately — gross revenue now equals adjusted revenue
        var arNum = Number(ar);
        $page.variables.grossRevenue   = arNum;
        $page.variables.grossMarginPct = arNum > 0
          ? Math.round(((arNum - ($page.variables.totalCost || 0)) / arNum) * 10000) / 100
          : 0;

        var model = $page.variables.revenueModel || '';
        var msg = discountPct.toFixed(2) + '% discount applied. ';

        if (model === 'Volume') {
          msg += 'RC labour rates and RLS bill rates updated (Volume line rates left unchanged — Volume Revenue is the reconciliation target).';
          if (result && result.newRcId) {
            msg += ' New RC version v' + result.newRcVersion + ' created (RC #' + result.newRcId + ').' +
                   (result.newRcVersion > 1 ? ' Previous version marked Superseded.' : '');
            // Keep rateCardId in sync so the "Go to Rate Card" link opens the new version
            $page.variables.rateCardId = result.newRcId;
          }
        } else if (model === 'Capacity' || model === 'Milestone') {
          msg += 'RC labour rates and RLS bill rates updated (Milestone amounts left unchanged — the Milestone total is the reconciliation target).';
        } else {
          msg += 'RC labour rates and RLS bill rates updated.';
        }
        msg += ' PNL recomputed.';

        await Actions.fireNotificationEvent(context, {
          summary: 'Discount Applied',
          message: msg,
          type: 'confirmation', displayMode: 'transient'
        });

        // Reset the Adjust Revenue inputs to the empty state — the discount is now
        // baked into the rates / gross revenue, so the Adjusted Revenue field,
        // Adjusted Margin % and Discount % clear back to their placeholder / "—"
        // state. Clear BOTH status flags so neither the green "discount applied
        // uniformly…" line (discountApplied) nor the amber "Revenue target saved…
        // adjust manually" line (adjustmentSaved && !discountApplied) lingers —
        // the toast already confirms the apply.
        $page.variables.adjustedRevenue = null;
        $page.variables.discountApplied = false;
        $page.variables.adjustmentSaved = false;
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
