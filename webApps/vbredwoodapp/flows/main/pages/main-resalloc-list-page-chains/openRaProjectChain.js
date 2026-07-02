/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /** Opens the selected project's Resource Allocation (main-res-allocation),
   *  passing the project name so it loads preselected. */
  class openRaProjectChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var name = $page.variables.pendingRaProjectName;
      if (!name) return;
      $application.variables.activeNav = 'main-res-allocation';
      await Actions.navigateToPage(context, {
        page: 'main-res-allocation',
        params: { projectName: name }
      });
    }
  }

  return openRaProjectChain;
});
