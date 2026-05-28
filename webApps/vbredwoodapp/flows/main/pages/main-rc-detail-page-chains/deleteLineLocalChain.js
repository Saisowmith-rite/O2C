/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteLineLocalChain extends ActionChain {

    async run(context, { lineNo } = {}) {
      const { $page } = context;

      if (!lineNo) return;

      var lines = JSON.parse(JSON.stringify($page.variables.linesArray || []));
      lines = lines.filter(function(l) { return l.lineNo !== lineNo; });

      for (var i = 0; i < lines.length; i++) {
        lines[i].lineNo = i + 1;
      }

      $page.variables.linesArray    = lines;
      $page.variables.linesADP.data = lines;
      $page.variables.isDirty       = true;

      await Actions.callChain(context, { chain: 'saveRateCardChain' });

      // Re-mark dirty after save (loadDetailPageChain resets isDirty after 500ms; outlast it)
      setTimeout(function() { $page.variables.isDirty = true; }, 600);
    }
  }

  return deleteLineLocalChain;
});
