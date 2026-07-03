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

      /* Persist the "Back to Estimation" context so the button survives sub-page
         round trips (Role Catalogue, Additional Info, UOM Billable) that reload the
         RC page without the returnEstimationId param — loadDetailPageChain restores
         it from here. Mirrors navigateToCreateRcChain; cleared by the rate-cards
         list / new-card / return-to-estimation chains. */
      try {
        sessionStorage.setItem('rcReturnEstimation', JSON.stringify({
          id:     $page.variables.estimationId,
          number: $page.variables.estimationNumber
        }));
      } catch (e) { /* non-fatal */ }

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
