/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /* "+ Create" — open the Rate Card / Revenue Model Definition create page for an
     estimation that has no rate card linked yet. The estimation's client,
     opportunity, revenue model and currency are seeded as a draft so the create form
     opens pre-filled; returnEstimationId makes returnToEstimationChain write the new
     RATE_CARD_ID back to the estimation on the way back, which lifts the rate-card
     gate (section cards become enabled). */
  class navigateToCreateRcChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var clientName = $page.variables.estClientName || '';
      var oppName    = $page.variables.estOpportunityName || '';

      // The rate-card form binds Client/Opportunity to their IDs, so resolve the
      // canonical customer_id + opportunity_id by name from the master LOVs before
      // seeding the draft (otherwise only Revenue Model + Currency, which match by
      // string value, would pre-fill).
      var clientId      = null;
      var opportunityId = null;
      try {
        var oppResp = await Actions.callRest(context, { endpoint: 'oc_lov/lovOpportunities' });
        if (oppResp && oppResp.ok) {
          var opps = (oppResp.body && oppResp.body.items) || [];
          var clientL = clientName.toLowerCase();
          var oppL    = oppName.toLowerCase();
          var oppMatch = opps.find(function(o) {
            return (o.opportunity_name || '').toLowerCase() === oppL &&
                   (o.client_name || '').toLowerCase() === clientL;
          });
          if (oppMatch) {
            opportunityId = oppMatch.opportunity_id;
            clientId      = oppMatch.client_id;
          }
        }
      } catch (e) { /* fall through to customer lookup */ }

      // Fall back to the customer LOV for the client_id if the opportunity match
      // did not yield one (e.g. opportunity not yet in the master list).
      if (clientId == null) {
        try {
          var custResp = await Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCustomers' });
          if (custResp && custResp.ok) {
            var custs = (custResp.body && custResp.body.items) || [];
            var cMatch = custs.find(function(c) {
              return (c.customer_name || '').toLowerCase() === clientName.toLowerCase();
            });
            if (cMatch) { clientId = cMatch.customer_id; }
          }
        } catch (e) { /* best-effort */ }
      }

      // Seed a "new rate card" draft (matched by !rcId && !draft.rateCardId in
      // loadDetailPageChain) so the create form opens with this estimation's header.
      try {
        sessionStorage.removeItem('rcUomBillableDraft');
        // Persist the "Back to Estimation" context so the button survives refreshes
        // and sub-page round trips on the rate-card page (loadDetailPageChain reads
        // this; the rate-cards list / new-card / return chains clear it).
        sessionStorage.setItem('rcReturnEstimation', JSON.stringify({
          id:     $page.variables.estimationId,
          number: $page.variables.estEstimationNumber || ''
        }));
        var draft = {
          rateCardId: null,
          headerRecord: {
            revenueModel:    $page.variables.estRevenueModel || 'Volume',
            clientId:        clientId,
            clientName:      clientName,
            opportunityName: oppName,
            opportunityId:   opportunityId,
            currencyCode:    $page.variables.estCurrencyCode || null,
            contractNumber:  $page.variables.estContractNumber || ''
          },
          linesArray: []
        };
        sessionStorage.setItem('rcDetailDraft', JSON.stringify(draft));
      } catch (e) { /* prefill is best-effort; create form still opens empty */ }

      await Actions.navigateToPage(context, {
        page: 'main-rc-detail',
        params: {
          returnEstimationId:     $page.variables.estimationId,
          returnEstimationNumber: $page.variables.estEstimationNumber || ''
        }
      });
    }
  }

  return navigateToCreateRcChain;
});
