/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class catalogueSubChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var sub = $page.variables.catalogueSubPage;
      if (!sub) return;

      context.$application.variables.activeNav = 'configuration';

      var pageMap = {
        units:        'main-units',
        items:        'main-items',
        itemGrouping: 'main-item-grouping'
      };
      var subPage = pageMap[sub] || 'main-items';
      await Actions.navigateToFlow(context, { flow: 'main', page: subPage });
    }
  }

  return catalogueSubChangedChain;
});
