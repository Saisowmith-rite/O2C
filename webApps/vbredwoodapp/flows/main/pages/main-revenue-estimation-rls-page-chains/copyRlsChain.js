/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class copyRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rlsId = $page.variables.pendingCopyRlsId;
      if (!rlsId) return;

      await Actions.fireNotificationEvent(context, {
        summary: 'Not Available',
        message: 'Copy resource is not yet supported. Please add the resource manually.',
        type: 'warning',
        displayMode: 'transient'
      });
    }
  }

  return copyRlsChain;
});
