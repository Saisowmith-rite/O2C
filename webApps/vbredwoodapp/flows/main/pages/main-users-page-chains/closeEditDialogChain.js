/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeEditDialogChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      $page.variables.editingUserId = null;
      var dlg = document.getElementById('editUserDialog');
      if (dlg) dlg.close();
    }
  }

  return closeEditDialogChain;
});
