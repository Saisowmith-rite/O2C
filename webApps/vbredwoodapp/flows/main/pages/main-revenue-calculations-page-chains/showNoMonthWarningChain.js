/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class showNoMonthWarningChain extends ActionChain {

    async run(context) {
      await Actions.fireNotificationEvent(context, {
        summary: 'Select month first',
        message: 'Please select at least one Calculation Month before entering Actual Volume.',
        type: 'warning',
        displayMode: 'transient'
      });
    }
  }

  return showNoMonthWarningChain;
});
