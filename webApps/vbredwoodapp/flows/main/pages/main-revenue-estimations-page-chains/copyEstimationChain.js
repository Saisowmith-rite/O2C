/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class copyEstimationChain extends ActionChain {

    async run(context, { estimationId } = {}) {
      const { $application } = context;
      if (!estimationId) return;

      try {
        // A body is REQUIRED: the copyEstimation handler is application/json-only,
        // so ORDS 400s a POST with no JSON body before the PL/SQL runs. newModel
        // is null here — the list-page copy always preserves the source model
        // (model change is offered only on the detail-page Copy dialog).
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/copyEstimation',
          uriParams: { id: estimationId },
          body: {
            user:     $application.variables.currentEmail || $application.variables.userName,
            newModel: null
          }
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
