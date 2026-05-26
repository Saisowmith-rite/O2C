/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToNewRateCardChain extends ActionChain {

    async run(context) {
      const { $flow } = context;
      $flow.variables.rcDetailDraft = null;
      await Actions.navigateToPage(context, {
        page: 'main-rc-detail'
      });
    }
  }

  return navigateToNewRateCardChain;
});
