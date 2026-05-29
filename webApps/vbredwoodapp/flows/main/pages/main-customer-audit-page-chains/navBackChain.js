/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navBackChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const sourcePage = $page.variables.sourcePageId || 'main-customer-groups';
      await Actions.navigateToPage(context, {
        page: sourcePage
      });
    }
  }

  return navBackChain;
});
