/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class shellNavExpandedChangedChain extends ActionChain {

    async run(context, { event } = {}) {
      const { $page } = context;
      if (event && event.detail && event.detail.value !== undefined) {
        $page.variables.navExpanded = event.detail.value;
      }
    }
  }

  return shellNavExpandedChangedChain;
});
