/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class addColaEntryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var entries = $page.variables.colaEntries || [];
      var next = entries.length > 0 ? Math.max.apply(null, entries.map(function(e) { return e.entryNo; })) + 1 : 1;
      var newEntries = entries.concat([{ entryNo: next, country: null, colaPercent: null, description: '', fromDate: '', toDate: '' }]);
      $page.variables.colaEntries = newEntries;
      $page.variables.colaEntriesADP.data = newEntries;
      // Clear stale snapshot so getColaRowsForSave rebuilds from the updated page variable
      try { sessionStorage.removeItem('oc_colaSnap_' + ($page.variables.rateCardId || 'new')); } catch(e) {}
      window._colaLive = null;
    }
  }

  return addColaEntryChain;
});
