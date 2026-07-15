/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Month filter changed in the detail view — rebuild the detail rows for the
     selected line, filtered to the chosen month ('' = all months + Total row). */
  class monthFilterChangedChain extends ActionChain {

    async run(context, { value } = {}) {
      const { $page } = context;

      var line = $page.variables.volLines[$page.variables.selectedLineIdx];
      if (!line) return;

      $page.variables.detailRowsADP.data = $page.functions.buildDetailRows(line, value || '', $page.variables.estimationId);
    }
  }

  return monthFilterChangedChain;
});
