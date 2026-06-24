/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveAdjustChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var estimationId = $page.variables.estimationId;
      var ar = $page.variables.adjustedRevenue;
      if (!estimationId || ar == null || ar === '' || Number(ar) <= 0) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Adjust Revenue', message: 'Enter an Adjusted Revenue greater than 0 before saving.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      var user = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS';
      var gr = $page.variables.grossRevenue || 0;
      var discountPct = (gr > 0 && Number(ar) > 0)
        ? parseFloat(((gr - Number(ar)) / gr * 100).toFixed(3))
        : 0;
      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/saveAdjustRevenue',
          uriParams: { id: estimationId },
          body: { adjustedRevenue: Number(ar), discountPct: discountPct, applyUniformly: 'N', user: user }
        });
        if (!resp.ok && resp.status !== 304) throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        await Actions.fireNotificationEvent(context, {
          summary: 'Saved', message: 'Revenue adjustment saved.', type: 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Error', message: (err && err.message) || 'Failed to save revenue adjustment.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveAdjustChain;
});
