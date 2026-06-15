/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class approveL1Chain extends ActionChain {

    async run(context, { estimationId } = {}) {
      const { $application } = context;
      if (!estimationId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/approveL1Estimation',
          uriParams: { id: estimationId },
          body: {
            actor:    $application.variables.currentEmail || $application.variables.userName,
            comments: 'Approved at L1.'
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Approved (L1)',
          message: 'Estimation approved at L1 and moved to Pending L2.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadEstimationsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to approve at L1.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return approveL1Chain;
});
