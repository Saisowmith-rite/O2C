/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class goBackChain extends ActionChain {

    async run(context) {
      await Actions.navigateToPage(context, {
        page: 'main-volume-detail',
        params: { rateCardId: context.$page.variables.rateCardId }
      });
    }
  }

  return goBackChain;
});
