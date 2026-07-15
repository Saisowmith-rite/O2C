/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /*
   * Back to the estimation detail page, carrying THIS page's estimationId — the
   * specific version currently being viewed. Explicit navigation (not
   * history.back()) so the detail page reloads the SAME version: history.back()
   * replays the original detail history entry (the latest version) and loses
   * the version the user switched to via Version History.
   */
  class navigateBackChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-detail',
        params: { estimationId: estimationId }
      });
    }
  }

  return navigateBackChain;
});
