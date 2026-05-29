/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navCustomerAuditChain extends ActionChain {

    async run(context) {
      await Actions.navigateToPage(context, {
        page: 'main-customer-audit',
        params: { sourcePageId: 'main-customer-groups' }
      });
    }
  }

  return navCustomerAuditChain;
});
