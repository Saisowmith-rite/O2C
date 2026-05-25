/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openApprovalHistoryChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;
      if (!rcId) return;

      await Actions.navigateToPage(context, {
        page: 'main-volume-approval-history',
        params: {
          rateCardId:     rcId,
          rateCardNumber: ($page.variables.headerRecord && $page.variables.headerRecord.rateCardNumber) || ''
        }
      });
    }
  }

  return openApprovalHistoryChain;
});
