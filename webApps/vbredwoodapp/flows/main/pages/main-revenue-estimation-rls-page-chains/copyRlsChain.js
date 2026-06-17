/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class copyRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rlsId = $page.variables.pendingCopyRlsId;
      if (!rlsId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/copyRlsResource',
          uriParams: { id: rlsId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Copied',
          message: 'Resource copied.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadRlsChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to copy resource.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return copyRlsChain;
});
