/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeAddItemGroupingDialogChain extends ActionChain {

    async run(context) {
      document.getElementById('addGroupingDialog').close();
    }
  }

  return closeAddItemGroupingDialogChain;
});
