/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tsSaveDraftChain extends ActionChain {

    async run(context) {
      await Actions.fireNotificationEvent(context, {
        summary: 'Saved',
        message: 'Timesheet draft saved.',
        type: 'confirmation', displayMode: 'transient'
      });
    }
  }

  return tsSaveDraftChain;
});
