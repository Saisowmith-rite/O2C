/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navCorpRoleMasterChain extends ActionChain {

    async run(context) {
      context.$application.variables.activeNav = 'main-corp-role-master';

      await Actions.navigateToFlow(context, {
        flow: 'main',
        page: 'main-corp-role-master'
      });
    }
  }

  return navCorpRoleMasterChain;
});
