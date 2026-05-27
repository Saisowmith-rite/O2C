/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class addColaEntryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var savedTab = $page.variables.activeTab;
      var entries = $page.variables.colaEntries || [];
      var next = entries.length > 0 ? Math.max.apply(null, entries.map(function(e) { return e.entryNo; })) + 1 : 1;
      $page.variables.colaEntries = entries.concat([{ entryNo: next, country: null, colaPercent: null, description: '', fromDate: '', toDate: '' }]);
      // VB's {{ }} two-way binding on oj-tab-bar can reset activeTab during re-render;
      // restore it synchronously and after a tick to cover both sync and deferred resets.
      $page.variables.activeTab = savedTab;
      await new Promise(function(resolve) { setTimeout(resolve, 0); });
      $page.variables.activeTab = savedTab;
    }
  }

  return addColaEntryChain;
});
