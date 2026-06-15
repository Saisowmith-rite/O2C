/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId     = $page.variables.estimationId;
      var estimationNumber = $page.variables.estimation && $page.variables.estimation.estimation_number;
      var estimationStatus = $page.variables.estimation && $page.variables.estimation.status;

      if (!estimationId) return;

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-rls',
        params: {
          estimationId:     estimationId,
          estimationNumber: estimationNumber || '',
          estimationStatus: estimationStatus || ''
        }
      });
    }
  }

  return navigateToRlsChain;
});
