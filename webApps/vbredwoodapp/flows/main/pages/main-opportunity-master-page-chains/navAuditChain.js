/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navAuditChain extends ActionChain {

    async run(context) {
      await Actions.navigateToPage(context, {
        page: 'main-customer-audit',
        params: { sourcePageId: 'main-opportunity-master' }
      });
    }
  }

  return navAuditChain;
});
