/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeLineDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      if ($page.variables.isCopiedLine) {
        var copiedNo = $page.variables.copiedLineNo;
        var lines = ($page.variables.linesArray || []).filter(function(l) { return l.lineNo !== copiedNo; });
        lines.forEach(function(l, i) { l.lineNo = i + 1; });
        $page.variables.linesArray    = lines;
        $page.variables.linesADP.data = lines;
        $page.variables.isCopiedLine  = false;
        $page.variables.copiedLineNo  = null;
      }

      document.getElementById('lineDialog').close();
      $page.variables.editingLineNo = null;
    }
  }

  return closeLineDialogChain;
});
