/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class goToRateCardChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.applyDialogOpen = false;

      var model = $page.variables.revenueModel || '';

      if (model === 'Capacity' || model === 'Milestone') {
        /* Revenue is driven by RC milestone fixed amounts — navigate to RC detail.
           Guard against null rateCardId: navigating to rc-detail without one causes
           VBCS to restore previous page state, which writes the wrong rate_card_id
           back to the estimation via returnToEstimationChain. */
        if (!$page.variables.rateCardId) {
          await Actions.fireNotificationEvent(context, {
            summary: 'No Rate Card linked',
            message: 'No Rate Card is linked to this estimation. Open the correct Rate Card from the list and use "Back to Estimation" to link it.',
            type: 'warning', displayMode: 'transient'
          });
          await Actions.navigateToPage(context, { page: 'main-rate-cards' });
          return;
        }
        await Actions.navigateToPage(context, {
          page: 'main-rc-detail',
          params: {
            rateCardId:             $page.variables.rateCardId,
            returnEstimationId:     $page.variables.estimationId,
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
