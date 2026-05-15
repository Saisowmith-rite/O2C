/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeAddUnitDialogChain extends ActionChain {

    async run(context) {
      document.getElementById('addUnitDialog').close();
    }
  }

  return closeAddUnitDialogChain;
});
