/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToRoleCatalogueChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      await Actions.navigateToPage(context, {
        page: 'main-rc-role-catalogue',
        params: {
          rateCardId:     $page.variables.rateCardId,
          rateCardNumber: $page.variables.headerRecord.rateCardNumber || '',
          clientId:       $page.variables.headerRecord.clientId,
          clientName:     $page.variables.headerRecord.clientName || ''
        }
      });
    }
  }

  return navigateToRoleCatalogueChain;
});
