/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddCFDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.editingCFId = null;
      $page.variables.newCFRecord = {
        currency_from: '', currency_to: '',
        effective_start_date: '', multiplier_rate: null, divisor: null
      };
      document.getElementById('addCFDialog').open();
    }
  }

  return openAddCFDialogChain;
});
