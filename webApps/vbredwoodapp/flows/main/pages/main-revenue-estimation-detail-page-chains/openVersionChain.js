/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /*
   * Opens a specific version of this estimation from the Version History dialog.
   * All versions share the same estimation_number; only the internal id (and
   * version_no) differ.
   *
   * Reloads the detail IN PLACE rather than navigating: navigateToPage() to the
   * page we are already on does NOT re-fire vbEnter, so loadEstimationDetailChain
   * would never run and the banner version_no + every section would stay on the
   * previously-viewed version. Setting estimationId and re-running the load chain
   * refreshes everything — including estimation.version_no (which drives the
   * banner chip) and estIsLatest (which locks superseded versions).
   */
  class openVersionChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var targetId = $page.variables.openVersionId;
      if (!targetId) return;

      $page.variables.versionHistoryDialogOpen = false;
      $page.variables.estimationId = targetId;
      await Actions.callChain(context, { chain: 'loadEstimationDetailChain' });
    }
  }

  return openVersionChain;
});
