/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class initLoginChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      if (window.__loginKeyHandler) {
        document.removeEventListener('keyup', window.__loginKeyHandler);
      }

      window.__loginKeyHandler = function (e) {
        if (e.key !== 'Enter') { return; }
        // keyup fires after JET has committed the input value to the bound variable
        var trigger = document.getElementById('btnEnterTrigger');
        if (trigger) { trigger.click(); }
      };

      // bubble phase, keyup — fires after JET commits value to $page.variables
      document.addEventListener('keyup', window.__loginKeyHandler);
    }
  }

  return initLoginChain;
});
