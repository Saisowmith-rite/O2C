/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class addColaEntryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var entries = $page.variables.colaEntries || [];
      var next = entries.length > 0 ? Math.max.apply(null, entries.map(function(e) { return e.entryNo; })) + 1 : 1;
      var updated = entries.concat([{ entryNo: next, country: null, colaPercent: null, description: '', fromDate: '', toDate: '' }]);
      $page.variables.colaEntries = updated;
      $page.variables.colaEntriesDisplay = updated.slice();
    }
  }

  return addColaEntryChain;
});
