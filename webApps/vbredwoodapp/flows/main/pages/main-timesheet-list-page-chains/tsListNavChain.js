/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /** Generic page navigation for the Timesheet list (e.g. Back → home). */
  class tsListNavChain extends ActionChain {

    async run(context, { page, nav } = {}) {
      if (!page) return;
      context.$application.variables.activeNav = nav || page;
      await Actions.navigateToPage(context, { page: page });
    }
  }

  return tsListNavChain;
});
