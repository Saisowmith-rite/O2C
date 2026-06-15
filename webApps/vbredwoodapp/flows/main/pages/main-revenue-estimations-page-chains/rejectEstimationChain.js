/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class rejectEstimationChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var estimationId = $page.variables.rejectTargetId;
      var comments     = $page.variables.rejectComments;

      if (!estimationId || !comments) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Rejection comments are required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      $page.variables.rejectDialogOpen = false;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/rejectEstimation',
          uriParams: { id: estimationId },
          body: {
            actor:    $application.variables.currentEmail || $application.variables.userName,
            comments: comments
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        $page.variables.rejectSuccessMsg        = 'Estimation rejected successfully.';
        $page.variables.rejectSuccessDialogOpen = true;

        await Actions.callChain(context, { chain: 'loadEstimationsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to reject estimation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return rejectEstimationChain;
});
