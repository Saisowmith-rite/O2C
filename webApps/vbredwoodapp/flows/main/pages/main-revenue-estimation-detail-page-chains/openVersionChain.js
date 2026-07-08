/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /*
   * Opens a specific version of this estimation from the Version History dialog
   * by navigating the detail page to that version's row id. All versions share
   * the same estimation_number; only the internal id (and version_no) differ.
   */
  class openVersionChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var targetId = $page.variables.openVersionId;
      if (!targetId) return;

      $page.variables.versionHistoryDialogOpen = false;
      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-detail',
        params: { estimationId: targetId }
      });
    }
  }

  return openVersionChain;
});
