/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveAndReturnChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var entries = ($page.variables.uomBillableEntries || []).filter(function(e) {
        return e.country && e.billableHours > 0;
      });

      try {
        sessionStorage.setItem('rcUomBillableDraft', JSON.stringify(entries));
      } catch (e) { /* no-op */ }

      if ($page.variables.rateCardId && entries.length > 0) {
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
