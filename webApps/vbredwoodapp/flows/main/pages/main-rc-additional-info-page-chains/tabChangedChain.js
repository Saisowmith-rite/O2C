/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tabChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      if ($page.variables.activeTab === 'cola') {
        // Refresh the ADP from colaEntries so edits made before switching away are visible
        var current = ($page.variables.colaEntries || []).slice();
        $page.variables.colaEntriesADP.data = current;
        $page.variables.colaEntriesDisplay = current;
      } else {
        $page.variables.colaEntriesDisplay = [];
      }
    }
  }

  return tabChangedChain;
});
