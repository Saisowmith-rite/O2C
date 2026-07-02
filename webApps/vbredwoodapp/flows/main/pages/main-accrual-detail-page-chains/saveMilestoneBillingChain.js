/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Persists the Milestone billing-confirmation ticks for the CURRENT accrual
   * period. Only milestones due this month (confirm_state === 'current') are
   * billable/editable, so only those are sent; past ones are already billed and
   * future ones are not yet billable. POSTs to the accrual milestones/confirm
   * endpoint (migration 60) via the ORDS base URL — the handler updates
   * oc_rc_milestone.accrual_status / billed_on / billed_by, scoped to the
   * accrual's rate card.
   *
   * Returns true on success (or when there is nothing to save), false on error.
   * Callers (Save Draft, Confirm Revenue) decide whether to surface a toast.
   */
  class saveMilestoneBillingChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      // Only relevant for the Milestone model.
      if ($page.variables.ad_modelKey !== 'milestone') return true;

      var id = $page.variables.ad_accrualId;
      if (!id) return true;

      var rows = $page.variables.msMilestones || [];
      // Billable rows are those due (on/after due date, not yet billed). Already
      // billed rows are locked and future ones aren't billable, so neither is sent.
      var items = rows
        .filter(function (r) { return r.confirm_state === 'due' && r.milestone_id != null; })
        .map(function (r) {
          var checked = !!(r.confirmArr && r.confirmArr.indexOf('yes') >= 0);
          return {
            milestoneId: Number(r.milestone_id),
            bill: checked ? 'Y' : 'N',
            confirmDate: r.confirm_date ? String(r.confirm_date).substring(0, 10) : null
          };
        });

      if (!items.length) return true;  // nothing due/editable this month

      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';

      try {
        var ORDS_BASE = $application.variables.ordsBaseUrl;
        var resp = await fetch(ORDS_BASE + '/oc/accrual/accruals/' + id + '/milestones/confirm', {
          method: 'POST', credentials: 'include',
          headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
          body: JSON.stringify({ confirmedBy: actor, items: items })
        });
        if (!resp.ok) {
          var b = null;
          try { b = await resp.json(); } catch (e) { /* ignore */ }
          throw new Error((b && b.error) || 'HTTP ' + resp.status);
        }
        return true;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Milestone Save Failed',
          message: err.message || 'Failed to save milestone billing confirmation.',
          type: 'error', displayMode: 'transient'
        });
        return false;
      }
    }
  }

  return saveMilestoneBillingChain;
});
