/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Persists the per-resource Billable / Non-Billable hour split the PM adjusted
   * on the Capacity accrual (Total TS Hours stays fixed). POSTs the current
   * capRows to accruals/:id/lines/adjust (migration 61) via the ORDS base URL —
   * the handler updates oc_accrual_line and re-derives calculated_revenue.
   *
   * Returns true on success (or nothing to save), false on error.
   */
  class saveCapacityAdjustChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var id = $page.variables.ad_accrualId;
      if (!id) return true;

      var rows = $page.variables.capRows || [];
      var items = rows
        .filter(function (r) { return r.line_id != null; })
        .map(function (r) {
          return {
            accrualLineId:    Number(r.line_id),
            billableHours:    Number(r.billable) || 0,
            nonBillableHours: Number(r.nonbill) || 0
          };
        });

      if (!items.length) return true;

      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';

      try {
        var ORDS_BASE = $application.variables.ordsBaseUrl;
        var resp = await fetch(ORDS_BASE + '/oc/accrual/accruals/' + id + '/lines/adjust', {
          method: 'POST', credentials: 'include',
          headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
          body: JSON.stringify({ updatedBy: actor, items: items })
        });
        if (!resp.ok) {
          var b = null;
          try { b = await resp.json(); } catch (e) { /* ignore */ }
          throw new Error((b && b.error) || 'HTTP ' + resp.status);
        }
        return true;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Adjustment Save Failed',
          message: err.message || 'Failed to save the billable / non-billable split.',
          type: 'error', displayMode: 'transient'
        });
        return false;
      }
    }
  }

  return saveCapacityAdjustChain;
});
