/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateBackChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        var draftStr = sessionStorage.getItem('rcDetailDraft');
        if (draftStr) {
          var draft = JSON.parse(draftStr);
          draft.uomBillableEntries = JSON.parse(JSON.stringify($page.variables.uomBillableEntries || []));
          sessionStorage.setItem('rcDetailDraft', JSON.stringify(draft));
        }
      } catch (e) { /* no-op */ }

      await Actions.navigateToPage(context, {
        page: 'main-rc-detail',
        params: {
          rateCardId: $page.variables.rateCardId
        }
      });
    }
  }

  return navigateBackChain;
});
