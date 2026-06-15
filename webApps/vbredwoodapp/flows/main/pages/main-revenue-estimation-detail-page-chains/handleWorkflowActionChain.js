/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class handleWorkflowActionChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      const action       = $page.variables.workflowAction;
      const estimationId = $page.variables.estimationId;
      if (!action || !estimationId) return;

      var endpointMap = {
        'submit':    'oc_estimation/submitEstimation',
        'approveL1': 'oc_estimation/approveL1Estimation',
        'approveL2': 'oc_estimation/approveL2Estimation',
        'reject':    'oc_estimation/rejectEstimation'
      };

      var endpoint = endpointMap[action];
      if (!endpoint) return;

      var body = {
        actor:    $application.variables.currentEmail || $application.variables.userName,
        comments: action === 'reject' ? ($page.variables.rejectComments || '') : ''
      };

      try {
        var response = await Actions.callRest(context, {
          endpoint: endpoint,
          uriParams: { id: estimationId },
          body: body
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var msgMap = {
          'submit':    'Estimation submitted for L1 approval.',
          'approveL1': 'L1 approval granted.',
          'approveL2': 'Final approval granted.',
          'reject':    'Estimation rejected.'
        };

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: msgMap[action] || 'Action completed.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadEstimationDetailChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Action failed.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return handleWorkflowActionChain;
});
