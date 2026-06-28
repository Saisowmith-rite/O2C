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

      // Use history.go(-1) instead of navigateToPage so RC detail is NOT pushed onto
      // the browser history stack. This way the browser back button from estimation
      // detail goes to estimations list, not back to RC detail.
      if (window.history.length > 1) {
        window.history.go(-1);
      } else {
        await Actions.navigateToPage(context, {
          page: 'main-revenue-estimation-detail',
          params: { estimationId: estId }
        });
      }
    }
  }

  return returnToEstimationChain;
});
