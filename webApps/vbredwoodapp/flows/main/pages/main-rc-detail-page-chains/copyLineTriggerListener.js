/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions', 'vb/action/actionUtils'], (ActionChain, Actions, ActionUtils) => {
  'use strict';

  class copyLineTriggerListener extends ActionChain {

    async run(context, { event }) {
      const { $page } = context;

      const lineNo = $page.variables.pendingCopyLineNo;
      if (!lineNo && lineNo !== 0) return;

      const lines     = $page.variables.linesArray || [];
      const sourceRow = lines.find(l => l.lineNo === lineNo);
      if (!sourceRow) return;

      const newRow = JSON.parse(JSON.stringify(sourceRow));

      const maxLineNo = lines.reduce((max, l) => Math.max(max, l.lineNo || 0), 0);
      newRow.lineNo = maxLineNo + 1;

      const updatedLines = [...lines, newRow];
      $page.variables.linesArray    = updatedLines;
      $page.variables.linesADP.data = updatedLines;
      $page.variables.isDirty       = true;

      // Flag this as a copy-initiated line so Cancel/X removes it
      $page.variables.isCopiedLine = true;
      $page.variables.copiedLineNo = newRow.lineNo;

      // Open the edit dialog pre-filled with the duplicated row's data
      await Actions.callChain(context, {
        chain: 'openEditLineChain',
        parameters: { lineNo: newRow.lineNo }
      });
    }
  }

  return copyLineTriggerListener;
});
