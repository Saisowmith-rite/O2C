/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tabChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      if ($page.variables.activeTab === 'cola') {
        $page.variables.colaEntriesDisplay = $page.variables.colaEntries.slice();
      } else {
        $page.variables.colaEntriesDisplay = [];
      }
    }
  }

  return tabChangedChain;
});
