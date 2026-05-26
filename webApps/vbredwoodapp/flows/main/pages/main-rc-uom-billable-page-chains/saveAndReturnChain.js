/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveAndReturnChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        sessionStorage.setItem('rcUomBillableDraft', JSON.stringify(
          $page.variables.uomBillableEntries || []
        ));
      } catch (e) { /* no-op */ }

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
