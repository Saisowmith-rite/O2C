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

      // Seed a "new rate card" draft (matched by !rcId && !draft.rateCardId in
      // loadDetailPageChain) so the create form opens with this estimation's header.
      try {
        sessionStorage.removeItem('rcUomBillableDraft');
        var draft = {
          rateCardId: null,
          headerRecord: {
            revenueModel:    $page.variables.estRevenueModel || 'Volume',
            clientId:        null,
            clientName:      $page.variables.estClientName || '',
            opportunityName: $page.variables.estOpportunityName || '',
            opportunityId:   null,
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
