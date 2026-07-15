/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Generic page navigation for the Estimation Lite detail (e.g. Back → list).
     Mirrors accrualNavChain so navigation resolves within the main flow. */
  class elNavChain extends ActionChain {

    async run(context, { page, nav } = {}) {
      if (!page) return;
      context.$application.variables.activeNav = nav || page;
      await Actions.navigateToPage(context, { page: page });
    }
  }

  return elNavChain;
});
