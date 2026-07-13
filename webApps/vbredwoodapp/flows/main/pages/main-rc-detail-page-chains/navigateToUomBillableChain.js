/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToUomBillableChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        sessionStorage.setItem('rcDetailDraft', JSON.stringify({
          rateCardId:       $page.variables.rateCardId,
          headerRecord:     $page.variables.headerRecord    || {},
          linesArray:       $page.variables.linesArray      || [],
          uomChangeWarning: $page.variables.uomChangeWarning || false,
          labourRatesData:  $page.variables.labourRatesData || [],
          volumeActiveTab:  $page.variables.volumeActiveTab || 'rateCardLines',
          isNewOpp:         !!$page.variables.isNewOpp,
          labourRatesLoaded: !!$page.variables.labourRatesLoaded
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
