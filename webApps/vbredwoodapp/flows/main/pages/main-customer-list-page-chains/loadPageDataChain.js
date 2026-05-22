/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadPageDataChain extends ActionChain {

    async run(context) {
      // Fetch groups first so groupsMap is built for name enrichment
      await Actions.callChain(context, { chain: 'fetchCustomerGroupsChain' });
      // Then fetch customers with group names resolved
      await Actions.callChain(context, { chain: 'fetchCustomersChain' });
      await Actions.callChain(context, { chain: 'fetchCustomerNamesChain' });
    }
  }

  return loadPageDataChain;
});
