/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class ccMonthNavChain extends ActionChain {

    async run(context, { month } = {}) {
      var label = month || 'the selected month';
      await Actions.fireNotificationEvent(context, {
        summary: 'Calendar',
        message: 'No calendar entries are configured for ' + label + ' (seed data covers Jun 2026 only).',
        type: 'info', displayMode: 'transient'
      });
    }
  }

  return ccMonthNavChain;
});
