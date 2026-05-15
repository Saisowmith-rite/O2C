/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class configNavClickChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      context.$application.variables.activeNav = 'configuration';

      // Navigate based on current dropdown state
      var cat = $page.variables.configCategory || 'customer';

      if (cat === 'catalogue') {
        var sub = $page.variables.catalogueSubPage || 'items';
        var subPage = sub === 'units' ? 'main-units' : 'main-items';
        await Actions.navigateToFlow(context, { flow: 'main', page: subPage });
      } else {
        var pageMap = {
          customer: 'main-customer',
          country: 'main-country',
          currency: 'main-currency',
          conversionFactor: 'main-conversion-factor'
        };
        await Actions.navigateToFlow(context, { flow: 'main', page: pageMap[cat] || 'main-customer' });
      }
    }
  }

  return configNavClickChain;
});
