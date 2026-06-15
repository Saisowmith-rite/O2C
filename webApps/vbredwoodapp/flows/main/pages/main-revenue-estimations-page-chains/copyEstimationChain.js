/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class copyEstimationChain extends ActionChain {

    async run(context, { estimationId } = {}) {
      if (!estimationId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/copyEstimation',
          uriParams: { id: estimationId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var newNumber = (response.body && response.body.estimation_number) || '';

        await Actions.fireNotificationEvent(context, {
          summary: 'Copied',
          message: 'Estimation copied' + (newNumber ? ' as ' + newNumber : '') + ' (new Draft).',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadEstimationsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to copy estimation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return copyEstimationChain;
});
