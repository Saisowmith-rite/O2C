/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navOpportunityMasterChain extends ActionChain {

    async run(context) {
      context.$application.variables.activeNav = 'main-opportunity-master';

      await Actions.navigateToFlow(context, {
        flow: 'main',
        page: 'main-opportunity-master'
      });
    }
  }

  return navOpportunityMasterChain;
});
