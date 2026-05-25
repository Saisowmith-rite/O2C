/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToDetailChain extends ActionChain {

    async run(context, { rateCardId } = {}) {
      if (!rateCardId) return;

      await Actions.navigateToPage(context, {
        page: 'main-rc-detail',
        params: { rateCardId: rateCardId }
      });
    }
  }

  return navigateToDetailChain;
});
