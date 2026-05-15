/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddUnitDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.editingUnitId = null;
      $page.variables.newUnitRecord = { unit_name: '', description: '' };
      document.getElementById('addUnitDialog').open();
    }
  }

  return openAddUnitDialogChain;
});
