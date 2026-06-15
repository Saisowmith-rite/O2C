/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class shellNavSelectionChangedChain extends ActionChain {

    async run(context, { event } = {}) {
      const { $page } = context;

      var item = event && event.detail && event.detail.value;
      if (!item) return;

      var sb = document.querySelector('.rw-sidebar');
      var bd = document.getElementById('sidebarBackdrop');
      if (sb) sb.classList.add('collapsed');
      if (bd) bd.classList.remove('visible');

      var pageMap = {
        'home':             { page: 'main-start',             nav: 'main-start' },
        'customer':         { page: 'main-customer',          nav: 'configuration' },
        'country':          { page: 'main-country',           nav: 'configuration' },
        'currency':         { page: 'main-currency',          nav: 'configuration' },
        'conversionFactor': { page: 'main-conversion-factor', nav: 'configuration' },
        'items':            { page: 'main-items',             nav: 'configuration' },
        'units':            { page: 'main-units',             nav: 'configuration' },
        'dateFormat':       { page: 'main-date-format',       nav: 'configuration' },
        'volume':           { page: 'main-rate-cards',        nav: 'billing-rc' },
        'revenueEstimations':   { page: 'main-revenue-estimations',  nav: 'main-revenue-estimations' },
        'revenueCalculations':  { page: 'main-revenue-calculations', nav: 'main-revenue-calculations' },
        'revenueCalc':          { page: 'main-revenue-calc',         nav: 'main-revenue-calc' },
        'users':            { page: 'main-users',             nav: 'main-users' }
      };

      var target = pageMap[item];
      if (!target) return;

      context.$application.variables.activeNav = target.nav;
      await Actions.navigateToFlow(context, { flow: 'main', page: target.page });
    }
  }

  return shellNavSelectionChangedChain;
});
