/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeAddCurrencyDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.newCurrencyRecord = { country_id: null, currency_code: '' };
      document.getElementById('addCurrencyDialog').close();
    }
  }

  return closeAddCurrencyDialogChain;
});
