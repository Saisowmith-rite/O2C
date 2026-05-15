/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openVersionViewChain extends ActionChain {

    async run(context, { historyId } = {}) {
      const { $page } = context;

      if (!historyId) return;

      await Actions.navigateToPage(context, {
        page: 'main-volume-version-view',
        params: {
          rateCardId:     $page.variables.rateCardId,
          rateCardNumber: $page.variables.rateCardNumber || '',
          historyId:      historyId
        }
      });
    }
  }

  return openVersionViewChain;
});
