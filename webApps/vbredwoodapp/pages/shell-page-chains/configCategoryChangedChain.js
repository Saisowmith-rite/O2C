/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class configCategoryChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var cat = $page.variables.configCategory;
      if (!cat) return;

      context.$application.variables.activeNav = 'configuration';

      var sb = document.querySelector('.rw-sidebar');
      var bd = document.getElementById('sidebarBackdrop');
      if (sb) sb.classList.add('collapsed');
      if (bd) bd.classList.remove('visible');

      if (cat === 'catalogue') {
        // Default to Items when Catalogue is first selected
        var sub = $page.variables.catalogueSubPage || 'items';
        $page.variables.catalogueSubPage = sub;
        var subPage = sub === 'units' ? 'main-units' : 'main-items';
        await Actions.navigateToFlow(context, { flow: 'main', page: subPage });
      } else {
        var pageMap = {
          customer:         'main-customer',
          country:          'main-country',
          currency:         'main-currency',
          conversionFactor: 'main-conversion-factor',
          dateFormat:       'main-date-format'
        };
        await Actions.navigateToFlow(context, { flow: 'main', page: pageMap[cat] || 'main-customer' });
      }
    }
  }

  return configCategoryChangedChain;
});
