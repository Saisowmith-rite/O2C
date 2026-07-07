/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveAndReturnChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var allEntries = $page.variables.uomBillableEntries || [];
      var entries = allEntries.filter(function(e) {
        return e.country && e.billableHours > 0;
      });

      var uom    = $page.variables.uom || '';
      var maxHrs = $page.functions.maxHoursForUom(uom); // undefined for unknown UOM

      // Block save if any row is incomplete (has one field but not the other)
      var hasIncompleteRow = allEntries.some(function(e) {
        return !e.country || !(e.billableHours > 0);
      });

      if (hasIncompleteRow) {
        var incompleteMsg = maxHrs
          ? 'Each row must have a country and billable hours between 1 and ' + maxHrs + ' (' + uom + ' UOM maximum). Correct the highlighted fields before saving.'
          : 'Each row must have a country and billable hours greater than 0. Correct the highlighted fields before saving.';
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: incompleteMsg,
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      // Enforce the per-UOM maximum hours cap
      if (maxHrs) {
        var exceedsCap = allEntries.some(function(e) { return e.billableHours > maxHrs; });
        if (exceedsCap) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Validation',
            message: 'UOM Billable Hours cannot exceed ' + maxHrs + ' when UOM is ' + uom + '.',
            type: 'warning',
            displayMode: 'transient'
          });
          return;
        }
      }

      try {
        sessionStorage.setItem('rcUomBillableDraft', JSON.stringify(entries));
      } catch (e) { /* no-op */ }

      // Always call API when rateCardId exists — including empty entries to clear DB rows
      if ($page.variables.rateCardId) {
        try {
          var saveResp = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/saveUomBillableHours',
            uriParams: { id: $page.variables.rateCardId },
            body: {
              uom:     $page.variables.uom || '',
              entries: entries.map(function(e) {
                return { country: e.country, billableHours: e.billableHours };
              })
            }
          });
          if (!saveResp.ok) {
            throw new Error((saveResp.body && saveResp.body.error) || 'HTTP ' + saveResp.status);
          }
        } catch (e) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to save UOM Billable Hours: ' + (e.message || 'Unknown error'),
            type: 'error',
            displayMode: 'transient'
          });
          return;
        }

        /* Recompute bill_rate_per_hour in oc_rc_labor_line using the new billable
           hours, then push the updated rates to all linked RLS lines.
           Both calls are non-fatal — a failure here must not block navigation. */
        var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
        var rcUser    = (context.$application && context.$application.variables &&
                        (context.$application.variables.currentEmail || context.$application.variables.userName)) || 'system';
        try {
          await fetch(ORDS_BASE + '/oc/ratecards/' + $page.variables.rateCardId + '/recompute-labor-rates', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ user: rcUser })
          });
        } catch (recomputeErr) {
          console.warn('[saveAndReturnChain] recompute-labor-rates non-fatal:', recomputeErr && recomputeErr.message);
        }
        try {
          await fetch(ORDS_BASE + '/oc/ratecards/' + $page.variables.rateCardId + '/sync-rls-bill-rates', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ user: rcUser })
          });
        } catch (syncErr) {
          console.warn('[saveAndReturnChain] sync-rls-bill-rates non-fatal:', syncErr && syncErr.message);
        }
      }

      await Actions.fireNotificationEvent(context, {
        summary: 'Saved',
        message: 'UOM Billable Hours saved.',
        type: 'confirmation',
        displayMode: 'transient'
      });

      await Actions.navigateToPage(context, {
        page: 'main-rc-detail',
        params: {
          rateCardId: $page.variables.rateCardId
        }
      });
    }
  }

  return saveAndReturnChain;
});
