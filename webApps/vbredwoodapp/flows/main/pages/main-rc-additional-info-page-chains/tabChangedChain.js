/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class tabChangedChain extends ActionChain {

    async run(context) {
      // No-op: COLA tab now uses oj-bind-for-each directly on colaEntries,
      // so data persists across tab switches without any ADP refresh.
    }
  }

  return tabChangedChain;
});
