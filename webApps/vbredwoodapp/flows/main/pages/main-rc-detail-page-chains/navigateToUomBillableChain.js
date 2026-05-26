/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToUomBillableChain extends ActionChain {

    async run(context) {
      const { $page, $flow } = context;

      $flow.variables.rcDetailDraft = {
        rateCardId:   $page.variables.rateCardId,
        headerRecord: JSON.parse(JSON.stringify($page.variables.headerRecord || {})),
        linesArray:   JSON.parse(JSON.stringify($page.variables.linesArray  || []))
      };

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
