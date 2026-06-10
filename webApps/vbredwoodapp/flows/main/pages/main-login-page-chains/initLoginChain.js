/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class initLoginChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      await Actions.callModuleFunction(context, {
        module: 'page',
        functionName: 'initEnterKey',
        parameters: []
      });
    }
  }

  return initLoginChain;
});
