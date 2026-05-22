/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeAddGroupDialogChain extends ActionChain {
    async run(context) {
      document.getElementById('addGroupDialog').close();
    }
  }

  return closeAddGroupDialogChain;
});
