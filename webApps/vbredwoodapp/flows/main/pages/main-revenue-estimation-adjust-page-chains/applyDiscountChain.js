/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyDiscountChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var estimationId = $page.variables.estimationId;
      var ar = $page.variables.adjustedRevenue;
      if (!estimationId || ar == null || ar === '' || Number(ar) <= 0) return;

      var user = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS';
      var gr = $page.variables.grossRevenue || 0;
      var discountPct = (gr > 0 && Number(ar) > 0)
        ? parseFloat(((gr - Number(ar)) / gr * 100).toFixed(3))
        : 0;
      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveAdjustRevenue',
          uriParams: { id: estimationId },
          body: { adjustedRevenue: Number(ar), discountPct: discountPct, applyUniformly: 'Y', user: user }
        });
        if (!resp.ok && resp.status !== 304) throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        $page.variables.discountApplied = true;
        await Actions.fireNotificationEvent(context, {
          summary: 'Discount Applied',
          message: 'Discount applied to the Bill Rate/hr of all roles.',
          type: 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Apply Error', message: (err && err.message) || 'Failed to apply discount.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return applyDiscountChain;
});
