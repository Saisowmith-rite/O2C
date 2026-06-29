/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';
  class openEstLiteChain extends ActionChain {
    async run(context) {
      const { $page, $application } = context;
      var ref = $page.variables.elPendingRef;
      if (!ref) return;
      $application.variables.estLiteEditId = ref;
      $application.variables.activeNav = 'main-estimation-lite-list';
      await Actions.navigateToFlow(context, { flow: 'main', page: 'main-estimation-lite-detail' });
    }
  }
  return openEstLiteChain;
});
