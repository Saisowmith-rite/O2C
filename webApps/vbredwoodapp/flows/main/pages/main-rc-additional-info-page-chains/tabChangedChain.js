/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tabChangedChain extends ActionChain {

    async run(context) {
      // Tab content is controlled by oj-bind-if in HTML; colaEntries drives rendering directly
    }
  }

  return tabChangedChain;
});
