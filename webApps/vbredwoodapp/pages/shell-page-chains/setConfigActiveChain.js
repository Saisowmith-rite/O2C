/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class setConfigActiveChain extends ActionChain {
    async run(context) {
      const { $page } = context;
      context.$application.variables.activeNav = 'configuration';
    }
  }

  return setConfigActiveChain;
});
