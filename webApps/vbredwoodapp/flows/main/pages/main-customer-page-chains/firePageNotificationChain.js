/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class firePageNotificationChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var payload = $page.variables.notifyPayload || {};
      await Actions.fireNotificationEvent(context, {
        summary: payload.summary || 'Notice',
        message: payload.message || '',
        type: payload.type || 'info',
        displayMode: 'transient'
      });
    }
  }

  return firePageNotificationChain;
});
