/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class catalogueSubChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var sub = $page.variables.catalogueSubPage;
      if (!sub) return;

      context.$application.variables.activeNav = 'configuration';

      var sb = document.querySelector('.rw-sidebar');
      var bd = document.getElementById('sidebarBackdrop');
      if (sb) sb.classList.add('collapsed');
      if (bd) bd.classList.remove('visible');

      var subPage = sub === 'units' ? 'main-units' : 'main-items';
      await Actions.navigateToFlow(context, { flow: 'main', page: subPage });
    }
  }

  return catalogueSubChangedChain;
});
