/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* Pick the rate card for this estimation — opportunity match first, then client+approved.
     Never falls back to an unrelated rate card. */
  function matchRateCard(allRc, clientName, oppName) {
    var clientL = (clientName || '').toLowerCase();
    var oppL    = (oppName || '').toLowerCase();
    var byOpp = oppL ? allRc.filter(function (rc) {
      return (rc.client_name || '').toLowerCase() === clientL &&
             (rc.opportunity_name || '').toLowerCase() === oppL;
    }) : [];
    if (byOpp.length) return byOpp[0];
    var byClientApproved = allRc.filter(function (rc) {
      return rc.status === 'Approved' && (rc.client_name || '').toLowerCase() === clientL;
    });
    if (byClientApproved.length) return byClientApproved[0];
    /* No match — do NOT fall back to an unrelated approved rate card */
    return null;
  }

  class navigateToRmdChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var clientName = $page.variables.estClientName || '';
      var oppName    = $page.variables.estOpportunityName || '';
      var estId      = $page.variables.estimationId;
      var estNumber  = $page.variables.estEstimationNumber || '';

      // Prefer the FK stored on the estimation; fall back to name-matching for
      // records created before RATE_CARD_ID was backfilled (pre-migration 12).
      var rcId = $page.variables.estRateCardId || null;
      if (!rcId) {
        try {
          var listResp = await Actions.callRest(context, {
            endpoint:   'oc_ratecard/listRateCards',
            uriParams:  {},
            parameters: { client_name: clientName }
          });
          if (listResp && listResp.ok) {
            var body = listResp.body || {};
            if (typeof body === 'string') { try { body = JSON.parse(body); } catch (e) { body = {}; } }
            var allRc = Array.isArray(body.items) ? body.items : (Array.isArray(body) ? body : []);
            var rc = matchRateCard(allRc, clientName, oppName);
            if (rc && rc.rate_card_id) rcId = rc.rate_card_id;
          }
        } catch (e) {
          console.warn('[navigateToRmd] listRateCards failed:', e && (e.message || e));
        }
      }

      if (rcId) {
        // Persist the "Back to Estimation" context so the button survives sub-page
        // round trips (Role Catalogue, Additional Info, UOM Billable) that reload the
        // RC page without the returnEstimationId param — loadDetailPageChain restores
        // it from here. Mirrors navigateToCreateRcChain; cleared by the rate-cards
        // list / new-card / return-to-estimation chains.
        try {
          sessionStorage.setItem('rcReturnEstimation', JSON.stringify({ id: estId, number: estNumber }));
        } catch (e) { /* non-fatal */ }

        // Open the matching Revenue Model Definition (rate card) detail.
        await Actions.navigateToPage(context, {
          page: 'main-rc-detail',
          params: {
            rateCardId: rcId,
            returnEstimationId: estId,
            returnEstimationNumber: estNumber
          }
        });
      } else {
        /* No RC linked and name-match failed — go to the Rate Cards list so the
           user can open and link the correct one. */
        await Actions.fireNotificationEvent(context, {
          summary: 'No Rate Card linked',
          message: 'No Rate Card is linked to this estimation. Open the correct Rate Card from the list and use "Back to Estimation" to link it.',
          type: 'warning', displayMode: 'transient'
        });
        await Actions.navigateToPage(context, { page: 'main-rate-cards' });
      }
    }
  }

  return navigateToRmdChain;
});
