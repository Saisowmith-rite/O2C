/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openVersionHistoryChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;

      if (!rcId) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Unavailable',
          message: 'Save this rate card before viewing its version history.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      await Actions.navigateToPage(context, {
        page: 'main-volume-version-history',
        params: {
          rateCardId:     rcId,
          rateCardNumber: ($page.variables.headerRecord && $page.variables.headerRecord.rateCardNumber) || ''
        }
      });
    }
  }

  return openVersionHistoryChain;
});
