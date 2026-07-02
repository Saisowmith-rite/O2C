/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Confirms the accrual (Draft -> Confirmed) via ORDS. The handler recomputes
   * line revenue, rolls it up to the header, and locks the record.
   */
  class adConfirmChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var id = $page.variables.ad_accrualId;

      if (!id) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Unavailable', message: 'No accrual is loaded to confirm.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if ($page.variables.ad_status === 'Confirmed') {
        await Actions.fireNotificationEvent(context, {
          summary: 'Already confirmed', message: 'This accrual is already confirmed.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      // BRD: Balance to Go can be confirmed only once the latest estimation version
      // is approved. Gate the Milestone model when an estimation exists but isn't
      // approved (no estimation on record → nothing to gate against).
      if ($page.variables.ad_modelKey === 'milestone'
          && $page.variables.ad_estLiteStatus
          && !$page.variables.ad_estLiteApproved) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Estimation not approved',
          message: 'The latest estimation for this project is "' + $page.variables.ad_estLiteStatus +
                   '". Revenue can be confirmed only after the estimation is approved.',
          type: 'error', displayMode: 'transient'
        });
        return;
      }

      try {
        // Milestone model: persist the PM's "Bill This Month" confirmations
        // before locking the accrual, so the confirmed milestones feed the
        // milestone revenue roll-up.
        if ($page.variables.ad_modelKey === 'milestone') {
          // Auto-populate the Confirmation Date (today) for any billable milestone
          // ticked "Bill this month" that doesn't already carry a date.
          var today = new Date();
          var todayStr = today.getFullYear() + '-' +
            ('0' + (today.getMonth() + 1)).slice(-2) + '-' + ('0' + today.getDate()).slice(-2);
          var ms = ($page.variables.msMilestones || []).slice();
          var touched = false;
          ms.forEach(function (m) {
            var checked = !!(m.confirmArr && m.confirmArr.indexOf('yes') >= 0);
            if (m.confirm_state === 'due' && checked && !m.confirm_date) {
              m.confirm_date = todayStr; touched = true;
            }
          });
          if (touched) {
            $page.variables.msMilestones = ms;
            $page.variables.msMilestonesADP.data = ms;
          }

          const msOk = await Actions.callChain(context, { chain: 'saveMilestoneBillingChain' });
          if (msOk === false) return;  // saveMilestoneBillingChain already surfaced the error
        }

        // Capacity model: persist the PM's Billable / Non-Billable hour split
        // before locking, so the confirmed revenue uses the adjusted billable hrs.
        if ($page.variables.ad_modelKey === 'capacity') {
          const capOk = await Actions.callChain(context, { chain: 'saveCapacityAdjustChain' });
          if (capOk === false) return;  // saveCapacityAdjustChain already surfaced the error
        }

        // For Capacity, pass the PM's revenue-source choice so the server
        // recomputes the confirmed total on the right basis (Time vs Milestone)
        // even if Save Draft wasn't clicked first.
        var confirmBody = { confirmedBy: actor };
        if ($page.variables.ad_modelKey === 'capacity') {
          confirmBody.revenueSource = ($page.variables.capRevSource === 'milestone') ? 'MILESTONE' : 'TIME';
        }

        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/confirmAccrual',
          uriParams: { id: id },
          body: confirmBody
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        $page.variables.ad_status = 'Confirmed';
        await Actions.fireNotificationEvent(context, {
          summary: 'Confirmed',
          message: (($page.variables.ad_model || '') + ' revenue confirmed for ' + ($page.variables.ad_projName || 'project') + '.').trim(),
          type: 'confirmation', displayMode: 'transient'
        });
        // Reload to reflect server-recomputed totals/status.
        await Actions.callChain(context, { chain: 'adLoadChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Confirm Failed', message: err.message || 'Failed to confirm accrual.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return adConfirmChain;
});
