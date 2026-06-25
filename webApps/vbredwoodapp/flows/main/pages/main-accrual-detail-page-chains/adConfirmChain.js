/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class adConfirmChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.ad_status = 'Confirmed';
      await Actions.fireNotificationEvent(context, {
        summary: 'Confirmed',
        message: (($page.variables.ad_model || '') + ' revenue confirmed for ' + ($page.variables.ad_projName || 'project') + '.').trim(),
        type: 'confirmation', displayMode: 'transient'
      });
    }
  }

  return adConfirmChain;
});
