/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class cancelEstimationChain extends ActionChain {

    async run(context, { estimationId } = {}) {
      const { $page, $application } = context;
      if (!estimationId) return;

      var comments = $page.variables.cancelComments || '';

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/cancelEstimation',
          uriParams: { id: estimationId },
          body: {
            actor:    $application.variables.currentEmail || $application.variables.userName,
            comments: comments
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        $page.variables.cancelSuccessMsg        = 'Estimation cancelled successfully.';
        $page.variables.cancelSuccessDialogOpen = true;

        await Actions.callChain(context, { chain: 'loadEstimationsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to cancel estimation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return cancelEstimationChain;
});
