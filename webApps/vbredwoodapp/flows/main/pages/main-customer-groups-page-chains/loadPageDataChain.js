/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadPageDataChain extends ActionChain {

    async run(context) {
      // Fetch groups first, then customers (used for delete validation)
      await Actions.callChain(context, { chain: 'fetchCustomerGroupsChain' });
      await Actions.callChain(context, { chain: 'fetchCustomersChain' });
    }
  }

  return loadPageDataChain;
});
