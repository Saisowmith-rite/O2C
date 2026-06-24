/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Navigate back to the estimation that opened this Revenue Model Definition.
     Only reachable when returnEstimationId was passed in (i.e. arrived from an
     estimation via the "Revenue Model Definition" button). */
  class returnToEstimationChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estId = $page.variables.returnEstimationId;
      if (estId == null || estId === '') return;

      /* Write the rate_card_id FK back to the estimation so compute_pnl can
         read milestones (Capacity) or labor lines (T&M) from the correct RC. */
      var rcId = $page.variables.rateCardId;
      if (rcId) {
        try {
          await Actions.callRest(context, {
            endpoint:   'oc_estimation/updateEstimation',
            uriParams:  { id: estId },
            body:       { rateCardId: rcId }
          });
        } catch (e) {
          console.warn('[returnToEstimation] rate_card_id link failed (non-fatal):', e && e.message);
        }
      }

      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-detail',
        params: { estimationId: estId }
      });
    }
  }

  return returnToEstimationChain;
});
