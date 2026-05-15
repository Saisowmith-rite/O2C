/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteLineLocalChain extends ActionChain {

    async run(context, { lineNo } = {}) {
      const { $page } = context;

      if (!lineNo) return;

      var lines = JSON.parse(JSON.stringify($page.variables.linesArray || []));
      lines = lines.filter(function(l) { return l.lineNo !== lineNo; });

      // Renumber remaining lines
      for (var i = 0; i < lines.length; i++) {
        lines[i].lineNo = i + 1;
      }

      $page.variables.linesArray = lines;
      $page.variables.linesADP.data = lines;

      // Persist immediately — local delete alone is lost on navigation
      await Actions.callChain(context, { chain: 'saveRateCardChain' });
    }
  }

  return deleteLineLocalChain;
});
