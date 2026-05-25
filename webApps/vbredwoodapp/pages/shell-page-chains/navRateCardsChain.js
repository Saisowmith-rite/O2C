/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navRateCardsChain extends ActionChain {

    async run(context) {
      context.$application.variables.activeNav = 'billing-rc';

      await Actions.navigateToFlow(context, {
        flow: 'main',
        page: 'main-rate-cards'
      });
    }
  }

  return navRateCardsChain;
});
