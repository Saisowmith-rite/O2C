/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateBackChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;

      if (rcId) {
        await Actions.navigateToPage(context, {
          page: 'main-volume-detail',
          params: { rateCardId: rcId }
        });
      } else {
        await Actions.navigateToPage(context, {
          page: 'main-volume'
        });
      }
    }
  }

  return navigateBackChain;
});
