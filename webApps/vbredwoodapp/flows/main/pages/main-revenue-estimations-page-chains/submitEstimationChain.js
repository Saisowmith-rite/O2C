/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class submitEstimationChain extends ActionChain {

    async run(context, { estimationId } = {}) {
      const { $application } = context;
      if (!estimationId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/submitEstimation',
          uriParams: { id: estimationId },
          body: {
            actor:    $application.variables.currentEmail || $application.variables.userName,
            comments: 'Submitted by ' + ($application.variables.userName || $application.variables.currentEmail || 'User')
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Submitted',
          message: 'Estimation submitted for L1 approval.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadEstimationsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to submit estimation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return submitEstimationChain;
});
