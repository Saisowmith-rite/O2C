/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class approveL2Chain extends ActionChain {

    async run(context, { estimationId } = {}) {
      const { $application } = context;
      if (!estimationId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/approveL2Estimation',
          uriParams: { id: estimationId },
          body: {
            actor:    $application.variables.currentEmail || $application.variables.userName,
            comments: 'Finance approved.'
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Approved',
          message: 'Estimation given final Finance approval.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadEstimationsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to approve at L2.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return approveL2Chain;
});
