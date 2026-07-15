/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToDetailChain extends ActionChain {

    async run(context, { rateCardId } = {}) {
      if (!rateCardId) return;

      // Opening a rate card from the list is not an estimation context — clear any
      // stale "Back to Estimation" marker so it doesn't show on this card.
      try { sessionStorage.removeItem('rcReturnEstimation'); } catch (e) { /* no-op */ }

      await Actions.navigateToPage(context, {
        page: 'main-rc-detail',
        params: { rateCardId: rateCardId }
      });
    }
  }

  return navigateToDetailChain;
});
