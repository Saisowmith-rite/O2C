/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openRejectDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Reset rejection comments
      $page.variables.rejectComments = '';

      // Open the reject dialog
      document.getElementById('rejectDialog').open();
    }
  }

  return openRejectDialogChain;
});
