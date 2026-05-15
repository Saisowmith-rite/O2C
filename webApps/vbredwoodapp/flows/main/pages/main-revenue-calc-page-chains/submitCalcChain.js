/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class submitCalcChain extends ActionChain {

    async run(context, { calcId } = {}) {
      const { $page } = context;

      if (!calcId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/submitRevenueCalc',
          uriParams: { id: calcId },
          body: { actor: 'VBCS_USER' }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Calculation submitted for L1 approval.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        // Reload list
        await Actions.callChain(context, { chain: 'loadCalcListChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to submit calculation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return submitCalcChain;
});
