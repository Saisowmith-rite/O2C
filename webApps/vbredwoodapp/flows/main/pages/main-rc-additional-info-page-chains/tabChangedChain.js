/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tabChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      if ($page.variables.activeTab === 'cola') {
        // Merge any _colaLive edits captured by captureColaField into colaEntries
        // before refreshing the ADP, so the table re-renders with the user's latest data.
        var live = window._colaLive || {};
        if (Object.keys(live).length > 0) {
          try {
            var merged = JSON.parse(JSON.stringify($page.variables.colaEntries || []));
            merged = merged.map(function(e) {
              var patch = live[Number(e.entryNo)];
              return patch ? Object.assign({}, e, patch) : e;
            });
            $page.variables.colaEntries = merged;
            $page.variables.colaEntriesADP.data = merged;
          } catch(ex) {
            $page.variables.colaEntriesADP.data = ($page.variables.colaEntries || []).slice();
          }
        } else {
          $page.variables.colaEntriesADP.data = ($page.variables.colaEntries || []).slice();
        }
      }
    }
  }

  return tabChangedChain;
});
