/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToAdditionalInfoChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      await Actions.navigateToPage(context, {
        page: 'main-rc-additional-info',
        params: {
          rateCardId:         $page.variables.rateCardId,
          rateCardNumber:     $page.variables.headerRecord.rateCardNumber || '',
          discount:           $page.variables.additionalDiscount,
          revenueCap:         $page.variables.additionalRevenueCap,
          paymentTerms:       $page.variables.additionalPaymentTerms,
          billingFreq:        $page.variables.additionalBillingFreq,
          specialConditions:  $page.variables.additionalSpecialConditions
        }
      });
    }
  }

  return navigateToAdditionalInfoChain;
});
