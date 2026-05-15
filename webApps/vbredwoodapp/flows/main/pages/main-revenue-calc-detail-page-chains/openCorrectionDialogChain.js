/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openCorrectionDialogChain extends ActionChain {

    async run(context, { lineId } = {}) {
      const { $page } = context;

      if (!lineId) return;

      // Store the line being corrected
      $page.variables.correctionLineId = lineId;
      $page.variables.correctionAmount = null;
      $page.variables.correctionComments = '';

      // Open the correction dialog
      document.getElementById('correctionDialog').open();
    }
  }

  return openCorrectionDialogChain;
});
