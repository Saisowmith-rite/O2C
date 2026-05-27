/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class setActiveTabChain extends ActionChain {

    async run(context, { newTab }) {
      const { $page } = context;
      if (newTab) {
        $page.variables.activeTab = newTab;
      }
    }
  }

  return setActiveTabChain;
});
