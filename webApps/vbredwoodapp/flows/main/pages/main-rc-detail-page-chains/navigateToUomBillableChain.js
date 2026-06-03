/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToUomBillableChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        sessionStorage.setItem('rcDetailDraft', JSON.stringify({
          headerRecord:     $page.variables.headerRecord    || {},
          linesArray:       $page.variables.linesArray      || [],
          uomChangeWarning: $page.variables.uomChangeWarning || false
        }));
      } catch (e) { /* no-op */ }

      await Actions.navigateToPage(context, {
        page: 'main-rc-uom-billable',
        params: {
          rateCardId:     $page.variables.rateCardId,
          rateCardNumber: $page.variables.headerRecord.rateCardNumber || '',
          uom:            $page.variables.headerRecord.uom || ''
        }
      });
    }
  }

  return navigateToUomBillableChain;
});
