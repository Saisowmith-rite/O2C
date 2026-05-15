/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class closeAddCountryDialogChain extends ActionChain {

    async run(context) {
      document.getElementById('addCountryDialog').close();
    }
  }

  return closeAddCountryDialogChain;
});
