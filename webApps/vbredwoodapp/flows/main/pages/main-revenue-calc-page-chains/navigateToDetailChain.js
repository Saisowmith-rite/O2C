/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToDetailChain extends ActionChain {

    async run(context, { calcId } = {}) {
      if (!calcId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-calc-detail',
        params: { calcId: calcId }
      });
    }
  }

  return navigateToDetailChain;
});
