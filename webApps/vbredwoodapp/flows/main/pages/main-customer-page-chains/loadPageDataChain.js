/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadPageDataChain extends ActionChain {

    async run(context) {
      // Fetch groups FIRST so groupsMap is built
      await Actions.callChain(context, { chain: 'fetchCustomerGroupsChain' });
      // Then fetch customers — groupsMap is now available for enrichment
      await Actions.callChain(context, { chain: 'fetchCustomersChain' });

      await Actions.callChain(context, {
        chain: 'fetchCustomerNamesChain',
      });
    }
  }

  return loadPageDataChain;
});
