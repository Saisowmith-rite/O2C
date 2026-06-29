/* Copyright (c) 2026, Oracle and/or its affiliates */
define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Submit = mark Submitted, persist, and return to the list. */
  class elSubmitChain extends ActionChain {
    async run(context) {
      const { $page, $application } = context;
      $page.variables.el_status = 'Submitted';
      var res = await Actions.callChain(context, { chain: 'elSaveChain' });
      if (res && res.saved === false) {
        $page.variables.el_status = 'Draft';   // validation failed — revert
        return;
      }
      $application.variables.activeNav = 'main-estimation-lite-list';
      await Actions.navigateToFlow(context, { flow: 'main', page: 'main-estimation-lite-list' });
    }
  }
  return elSubmitChain;
});
