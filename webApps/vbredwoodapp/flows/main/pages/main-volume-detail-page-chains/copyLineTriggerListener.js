define([
  'vb/action/actionChain',
  'vb/action/actions',
  'vb/action/actionUtils',
], (ActionChain, Actions, ActionUtils) => {
  'use strict';

  class copyLineTriggerListener extends ActionChain {

    async run(context, { event }) {
      const { $page } = context;

      // 1. Get the lineNo to copy
      const lineNo = $page.variables.pendingCopyLineNo;
      if (!lineNo && lineNo !== 0) return;

      // 2. Get current lines array
      const lines = $page.variables.linesArray || [];

      // 3. Find the source row
      const sourceRow = lines.find(l => l.lineNo === lineNo);
      if (!sourceRow) return;

      // 4. Deep copy the row
      const newRow = JSON.parse(JSON.stringify(sourceRow));

      // 5. Assign new unique lineNo (max + 1)
      const maxLineNo = lines.reduce((max, l) => Math.max(max, l.lineNo || 0), 0);
      newRow.lineNo = maxLineNo + 1;

      // 6. ✅ Update BOTH — linesArray AND linesADP.data
      const updatedLines = [...lines, newRow];
      $page.variables.linesArray = updatedLines;
      $page.variables.linesADP.data = updatedLines;

      // 7. Show success notification
      await Actions.fireNotificationEvent(context, {
        summary: 'Copied',
        message: 'Line duplicated. Click Save Draft to save.',
        type: 'confirmation',
        displayMode: 'transient'
      });
    }
  }

  return copyLineTriggerListener;
});