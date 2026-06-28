/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Navigate back to the estimation that opened this Revenue Model Definition.
     Only reachable when returnEstimationId was passed in (i.e. arrived from an
     estimation via the "Revenue Model Definition" button).
     Writes the rate_card_id FK back to the estimation so the bill rate lookup
     and compute_pnl work correctly for T&M and Capacity models. */
  class returnToEstimationChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estId = $page.variables.returnEstimationId;
      if (estId == null || estId === '') return;

      // Returning to the estimation — the marker has done its job.
      try { sessionStorage.removeItem('rcReturnEstimation'); } catch (e) { /* no-op */ }

      var rcId = $page.variables.rateCardId;
      if (rcId) {
        try {
          var resp = await Actions.callRest(context, {
            endpoint:  'oc_estimation/updateEstimation',
            uriParams: { id: estId },
            body:      { rateCardId: rcId }
          });
          if (!resp.ok) {
            await Actions.fireNotificationEvent(context, {
              summary: 'Rate Card Link Failed',
              message: (resp.body && resp.body.error) || ('HTTP ' + resp.status),
              type: 'error', displayMode: 'transient'
            });
          }
        } catch (e) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Rate Card Link Failed',
            message: e && e.message ? e.message : 'Network error linking rate card.',
            type: 'error', displayMode: 'transient'
          });
        }
      }

      // Navigate explicitly to the estimation. history.go(-1) is unreliable here:
      // after visiting RC sub-pages (e.g. UOM Billable Hours → Save & Return) the
      // previous history entry is the sub-page, not the estimation, so going back one
      // step would land on the wrong page. An explicit navigate always lands correctly.
      await Actions.navigateToPage(context, {
        page: 'main-revenue-estimation-detail',
        params: { estimationId: estId }
      });
    }
  }

  return returnToEstimationChain;
});
