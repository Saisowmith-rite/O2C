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

      // Block save if any row is incomplete (has one field but not the other)
      var hasIncompleteRow = allEntries.some(function(e) {
        return !e.country || !(e.billableHours > 0);
      });

      if (hasIncompleteRow) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Each row must have a country and billable hours greater than 0. Remove empty rows before saving.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      // Daily UOM: billable hours cannot exceed 24
      if (($page.variables.uom || '').toLowerCase() === 'daily') {
        var exceedsDaily = allEntries.some(function(e) { return e.billableHours > 24; });
        if (exceedsDaily) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Validation',
            message: 'UOM Billable Hours cannot exceed 24 when UOM is Daily.',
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
