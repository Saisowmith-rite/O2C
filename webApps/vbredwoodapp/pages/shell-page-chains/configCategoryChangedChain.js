/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class configCategoryChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var cat = $page.variables.configCategory;
      if (!cat) return;

      context.$application.variables.activeNav = 'configuration';

      if (cat === 'customer') {
        var sub = $page.variables.customerSubPage || 'groups';
        $page.variables.customerSubPage = sub;
        var subPage = sub === 'customers' ? 'main-customer-list' : 'main-customer-groups';
        await Actions.navigateToFlow(context, { flow: 'main', page: subPage });
      } else if (cat === 'catalogue') {
        // Default to Item Grouping when Catalogue is first selected (menu order:
        // Item Grouping, Units, Items).
        var sub = $page.variables.catalogueSubPage || 'itemGrouping';
        $page.variables.catalogueSubPage = sub;
        var catMap = { itemGrouping: 'main-item-grouping', units: 'main-units', items: 'main-items' };
        await Actions.navigateToFlow(context, { flow: 'main', page: catMap[sub] || 'main-item-grouping' });
      } else {
        var pageMap = {
          country:          'main-country',
          currency:         'main-currency',
          conversionFactor: 'main-conversion-factor',
          dateFormat:       'main-date-format'
        };
        await Actions.navigateToFlow(context, { flow: 'main', page: pageMap[cat] || 'main-customer-groups' });
      }
    }
  }

  return configCategoryChangedChain;
});
