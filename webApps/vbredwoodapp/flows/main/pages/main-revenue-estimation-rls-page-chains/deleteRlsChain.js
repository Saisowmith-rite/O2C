/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rlsId        = $page.variables.pendingDeleteRlsId;
      var estimationId = $page.variables.estimationId;
      if (!rlsId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/deleteRlsLine',
          uriParams: { id: estimationId, line_id: rlsId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Deleted',
          message: 'Resource removed from loading sheet.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadRlsChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to delete resource.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return deleteRlsChain;
});
