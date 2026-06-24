/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class goToRateCardChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.applyDialogOpen = false;

      var model = $page.variables.revenueModel || '';

      if (model === 'Capacity' || model === 'Milestone') {
        /* Revenue is driven by RC milestone fixed amounts — navigate to RC detail */
        await Actions.navigateToPage(context, {
          page: 'main-rc-detail',
          params: {
            rateCardId:            $page.variables.rateCardId,
            returnEstimationId:    $page.variables.estimationId,
            returnEstimationNumber: $page.variables.estimationNumber
          }
        });
      } else {
        /* T&M / Labor — navigate to Rate Cards to adjust bill rates */
        await Actions.navigateToPage(context, { page: 'main-rate-cards' });
      }
    }
  }

  return goToRateCardChain;
});
