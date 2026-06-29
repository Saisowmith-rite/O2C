/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';
  class newEstLiteChain extends ActionChain {
    async run(context) {
      const { $application } = context;
      $application.variables.estLiteEditId = '';   // empty => create new
      $application.variables.activeNav = 'main-estimation-lite-list';
      await Actions.navigateToFlow(context, { flow: 'main', page: 'main-estimation-lite-detail' });
    }
  }
  return newEstLiteChain;
});
