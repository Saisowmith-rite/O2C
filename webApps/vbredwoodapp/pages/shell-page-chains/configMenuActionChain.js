/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class configMenuActionChain extends ActionChain {

    async run(context, { event } = {}) {
      const { $page } = context;

      var targetPage = null;

      if (event && event.detail) {
        targetPage = event.detail.selectedValue;

        if (!targetPage && event.detail.item) {
          var item = event.detail.item;
          targetPage = item.value || item.id;
        }
      }

      if (!targetPage && event && event.target) {
        var id = event.target.id || '';
        if (id.indexOf('menu-') === 0) {
          targetPage = id.replace('menu-', 'main-');
        }
      }

      if (!targetPage) {
        return;
      }

      context.$application.variables.activeNav = 'configuration';

      await Actions.navigateToFlow(context, {
        flow: 'main',
        page: targetPage
      });
    }
  }

  return configMenuActionChain;
});
