/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Item-name click in the list table — open the month-wise detail view
     for that volume line. */
  class openLineDetailChain extends ActionChain {

    async run(context, { lineIdx } = {}) {
      const { $page } = context;

      var line = $page.variables.volLines[lineIdx];
      if (!line) return;

      $page.variables.selectedLineIdx  = lineIdx;
      $page.variables.selectedItemName = line.item_name;
      $page.variables.selectedUnitName = line.unit_name;
      $page.variables.selectedBaseline = line.baseline;
      $page.variables.monthFilter = '';
      $page.variables.detailRowsADP.data = $page.functions.buildDetailRows(line, '', $page.variables.estimationId);
      $page.variables.activeView = 'detail';
    }
  }

  return openLineDetailChain;
});
