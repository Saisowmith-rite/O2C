/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class initLoginChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      if (window.__loginKeyHandler) {
        document.removeEventListener('keydown', window.__loginKeyHandler, true);
      }

      window.__loginKeyHandler = function (e) {
        if (e.key !== 'Enter') { return; }
        // Always-present hidden button — VB listener is always attached
        var trigger = document.getElementById('btnEnterTrigger');
        if (trigger) { trigger.click(); }
      };

      // capture:true fires before JET processes the event
      document.addEventListener('keydown', window.__loginKeyHandler, true);
    }
  }

  return initLoginChain;
});
