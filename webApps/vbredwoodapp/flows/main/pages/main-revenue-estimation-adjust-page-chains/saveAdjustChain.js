/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveAdjustChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var ar = $page.variables.adjustedRevenue;
      if (ar == null || ar === '' || Number(ar) <= 0) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Adjust Revenue',
          message: 'Enter an Adjusted Revenue greater than 0 before saving.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      // Open the uniform-vs-manual confirmation dialog.
      // Actual save happens in applyDiscountChain (Yes — auto-discounts RC
      // labour + RLS rates, stays here) or saveManualChain (No — no rate
      // change, just records the target and routes to the Rate Card for the
      // user to adjust bill rates themselves).
      document.getElementById('uniformDiscountDialog').open();
    }
  }

  return saveAdjustChain;
});
