/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tsViewChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var emp = $page.variables.tsViewEmp || 'resource';
      await Actions.fireNotificationEvent(context, {
        summary: 'Timesheet',
        message: 'Timesheet detail for ' + emp + ' opened.',
        type: 'info', displayMode: 'transient'
      });
    }
  }

  return tsViewChain;
});
