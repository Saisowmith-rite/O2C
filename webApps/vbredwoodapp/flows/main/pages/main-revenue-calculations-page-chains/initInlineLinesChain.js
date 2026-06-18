/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class initInlineLinesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Point the table's data provider at the SAME array the editable cells
      // write to ($variables.linesArray), so edits persist and the table
      // renders the same objects (shared identity).
      $page.variables.linesADP.data = $page.variables.linesArray;
    }
  }

  return initInlineLinesChain;
});
