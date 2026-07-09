/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Expand/collapse the Header Details panel. */
  class toggleHeaderDetailsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.headerExpanded = !$page.variables.headerExpanded;
    }
  }

  return toggleHeaderDetailsChain;
});
