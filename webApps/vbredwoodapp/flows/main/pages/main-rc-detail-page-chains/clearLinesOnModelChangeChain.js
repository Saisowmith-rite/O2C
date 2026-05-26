/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class clearLinesOnModelChangeChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Only clear on new rate card; existing rate cards have a readonly revenue model
      if ($page.variables.rateCardId) return;

      $page.variables.linesArray    = [];
      $page.variables.linesADP.data = [];

      try { sessionStorage.removeItem('rcUomBillableDraft'); } catch (e) { /* no-op */ }
    }
  }

  return clearLinesOnModelChangeChain;
});
