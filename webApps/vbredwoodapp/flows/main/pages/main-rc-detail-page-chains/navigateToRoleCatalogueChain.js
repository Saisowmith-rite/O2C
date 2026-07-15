/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToRoleCatalogueChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        sessionStorage.setItem('rcDetailDraft', JSON.stringify({
          rateCardId:      $page.variables.rateCardId,
          headerRecord:    $page.variables.headerRecord,
          linesArray:      $page.variables.linesArray,
          labourRatesData: $page.variables.labourRatesData || [],
          volumeActiveTab: $page.variables.volumeActiveTab || 'rateCardLines',
          isNewOpp:         !!$page.variables.isNewOpp,
          uomChangeWarning: $page.variables.uomChangeWarning || false,
          labourRatesLoaded: !!$page.variables.labourRatesLoaded
        }));
      } catch (e) { /* non-fatal */ }

      await Actions.navigateToPage(context, {
        page: 'main-rc-role-catalogue',
        params: {
          rateCardId:     $page.variables.rateCardId,
          rateCardNumber: $page.variables.headerRecord.rateCardNumber || '',
          clientId:       $page.variables.headerRecord.clientId,
          clientName:     $page.variables.headerRecord.clientName || ''
        }
      });
    }
  }

  return navigateToRoleCatalogueChain;
});
