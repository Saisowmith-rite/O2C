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
      // Open the discount confirmation dialog. Either choice discounts RC
      // labour rates + RLS bill rates the same way — applyDiscountChain
      // ("Apply Only") stays here; saveManualChain ("Apply and Go to Rate
      // Card") also routes the user to reconcile Milestones / Estimated
      // Revenue afterward.
      document.getElementById('uniformDiscountDialog').open();
    }
  }

  return saveAdjustChain;
});
