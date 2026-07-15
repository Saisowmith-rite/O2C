/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class goToRateCardChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      if (!$page.variables.rateCardId) {
        await Actions.fireNotificationEvent(context, {
          summary: 'No Rate Card linked',
          message: 'No Rate Card is linked to this estimation. Open the correct Rate Card from the list and use "Back to Estimation" to link it.',
          type: 'warning', displayMode: 'transient'
        });
        await Actions.navigateToPage(context, { page: 'main-rate-cards' });
        return;
      }

      /* Navigate to RC detail so the user can fix the estimated_revenue mismatch.
         For T&M: update the estimated_revenue field in the RC header.
         For Capacity/Milestone: update milestone amounts, then save. */
      await Actions.navigateToPage(context, {
        page: 'main-rc-detail',
        params: {
          rateCardId:             $page.variables.rateCardId,
          returnEstimationId:     $page.variables.estimationId,
          returnEstimationNumber: $page.variables.estimationNumber
        }
      });
    }
  }

  return goToRateCardChain;
});
