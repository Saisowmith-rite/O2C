/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class rejectCalcChain extends ActionChain {

    async run(context, { calcId, comments } = {}) {
      const { $page } = context;

      if (!calcId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/rejectRevenueCalc',
          uriParams: { id: calcId },
          body: { actor: 'VBCS_USER', comments: comments || '' }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Calculation rejected.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        // Reload list
        await Actions.callChain(context, { chain: 'loadCalcListChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to reject calculation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return rejectCalcChain;
});
