/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToAdditionalInfoChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        sessionStorage.setItem('rcDetailDraft', JSON.stringify({
          rateCardId:      $page.variables.rateCardId,
          headerRecord:    $page.variables.headerRecord,
          linesArray:      $page.variables.linesArray,
          labourRatesData: $page.variables.labourRatesData || [],
          volumeActiveTab: $page.variables.volumeActiveTab || 'rateCardLines'
        }));
      } catch (e) { /* non-fatal */ }

      await Actions.navigateToPage(context, {
        page: 'main-rc-additional-info',
        params: {
          rateCardId:             $page.variables.rateCardId || '',
          rateCardNumber:         $page.variables.headerRecord.rateCardNumber || '',
          uom:                    $page.variables.headerRecord.uom || '',
          returnEstimationId:     $page.variables.returnEstimationId || null,
          returnEstimationNumber: $page.variables.returnEstimationNumber || ''
        }
      });
    }
  }

  return navigateToAdditionalInfoChain;
});
