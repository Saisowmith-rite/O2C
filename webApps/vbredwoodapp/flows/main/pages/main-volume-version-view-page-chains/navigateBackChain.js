/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateBackChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      await Actions.navigateToPage(context, {
        page: 'main-volume-version-history',
        params: {
          rateCardId:     $page.variables.rateCardId,
          rateCardNumber: $page.variables.rateCardNumber || ''
        }
      });
    }
  }

  return navigateBackChain;
});
