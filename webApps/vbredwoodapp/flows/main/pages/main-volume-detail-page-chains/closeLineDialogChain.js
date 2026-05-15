/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeLineDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      document.getElementById('lineDialog').close();
      $page.variables.editingLineNo = null;
    }
  }

  return closeLineDialogChain;
});
