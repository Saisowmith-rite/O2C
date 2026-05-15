/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class approveCalcChain extends ActionChain {

    async run(context, { value } = {}) {
      const { $page } = context;

      if (!value) return;

      // value format: "calcId|status"
      var parts = String(value).split('|');
      var calcId = parts[0];
      var status = parts[1];

      try {
        var endpoint = (status === 'PendingL1')
          ? 'oc_revenuecalc/approveL1RevenueCalc'
          : 'oc_revenuecalc/finalApproveRevenueCalc';

        var response = await Actions.callRest(context, {
          endpoint: endpoint,
          uriParams: { id: calcId },
          body: { actor: 'VBCS_USER' }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: status === 'PendingL1' ? 'L1 Approved.' : 'Final Approved (Posted).',
          type: 'confirmation',
          displayMode: 'transient'
        });

        // Reload list
        await Actions.callChain(context, { chain: 'loadCalcListChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to approve calculation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return approveCalcChain;
});
