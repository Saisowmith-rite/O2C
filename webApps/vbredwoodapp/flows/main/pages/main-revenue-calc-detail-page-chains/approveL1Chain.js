/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class approveL1Chain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var calcId = $page.variables.calcRecord.calcId;

      if (!calcId) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/approveL1RevenueCalc',
          uriParams: { id: calcId },
          body: { actor: 'VBCS_USER' }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'L1 approval granted.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        // Reload to reflect new status
        var detResp = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/getRevenueCalcById',
          uriParams: { id: calcId }
        });
        if (detResp.ok) {
          $page.variables.calcRecord.status = detResp.body.status || 'PendingL2';
        }

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to approve calculation.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return approveL1Chain;
});
