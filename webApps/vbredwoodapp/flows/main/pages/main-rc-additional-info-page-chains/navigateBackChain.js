/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateBackChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      await Actions.navigateToPage(context, {
        page: 'main-rc-detail',
        params: {
          rateCardId:             $page.variables.rateCardId,
          returnEstimationId:     $page.variables.returnEstimationId || null,
          returnEstimationNumber: $page.variables.returnEstimationNumber || ''
        }
      });
    }
  }

  return navigateBackChain;
});
