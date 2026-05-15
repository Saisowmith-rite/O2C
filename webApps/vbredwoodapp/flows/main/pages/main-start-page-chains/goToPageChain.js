/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class goToPageChain extends ActionChain {

    async run(context, { page, nav } = {}) {
      if (!page) return;

      // Update sidebar active state via application-level variable
      context.$application.variables.activeNav = nav || page;

      await Actions.navigateToPage(context, {
        page: page
      });
    }
  }

  return goToPageChain;
});
