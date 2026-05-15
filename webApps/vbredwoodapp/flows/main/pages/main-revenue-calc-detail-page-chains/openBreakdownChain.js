/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openBreakdownChain extends ActionChain {

    async run(context, { lineId } = {}) {
      const { $page } = context;

      if (!lineId) return;

      // Find the line in the array
      var line = null;
      for (var i = 0; i < $page.variables.linesArray.length; i++) {
        if ($page.variables.linesArray[i].lineId === lineId) {
          line = $page.variables.linesArray[i];
          break;
        }
      }

      if (!line) return;

      // Parse and format breakdown JSON
      var text = 'No breakdown available.';
      if (line.breakdownJson) {
        try {
          var obj = JSON.parse(line.breakdownJson);
          text = JSON.stringify(obj, null, 2);
        } catch (e) {
          text = line.breakdownJson;
        }
      }

      $page.variables.breakdownText = text;

      // Open the breakdown dialog
      document.getElementById('breakdownDialog').open();
    }
  }

  return openBreakdownChain;
});
