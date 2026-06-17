/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navCorpRateMasterChain extends ActionChain {

    async run(context) {
      context.$application.variables.activeNav = 'main-corp-rate-master';

      await Actions.navigateToFlow(context, {
        flow: 'main',
        page: 'main-corp-rate-master'
      });
    }
  }

  return navCorpRateMasterChain;
});
