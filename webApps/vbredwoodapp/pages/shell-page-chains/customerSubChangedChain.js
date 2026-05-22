/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class customerSubChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var sub = $page.variables.customerSubPage;
      if (!sub) return;

      context.$application.variables.activeNav = 'configuration';

      var subPage = sub === 'customers' ? 'main-customer-list' : 'main-customer-groups';
      await Actions.navigateToFlow(context, { flow: 'main', page: subPage });
    }
  }

  return customerSubChangedChain;
});
