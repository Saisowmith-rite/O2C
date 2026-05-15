/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeLineViewChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var dlg = document.getElementById('lineViewDialog');
      if (dlg && dlg.close && dlg.isOpen && dlg.isOpen()) { dlg.close(); }

      $page.variables.viewingLineNo = null;
      $page.variables.pendingViewLineNo = null;
    }
  }

  return closeLineViewChain;
});
