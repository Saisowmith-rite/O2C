/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openVersionHistoryChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;

      if (!rcId) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Unavailable',
          message: 'Save this rate card before viewing its version history.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      // Preserve unsaved edits across the round trip, same as the Role Catalogue /
      // UOM Billable / Additional Info navigations — loadDetailPageChain restores this.
      try {
        sessionStorage.setItem('rcDetailDraft', JSON.stringify({
          rateCardId:       $page.variables.rateCardId,
          headerRecord:     $page.variables.headerRecord,
          linesArray:       $page.variables.linesArray,
          labourRatesData:  $page.variables.labourRatesData || [],
          volumeActiveTab:  $page.variables.volumeActiveTab || 'rateCardLines',
          isNewOpp:         !!$page.variables.isNewOpp,
          uomChangeWarning: $page.variables.uomChangeWarning || false,
          labourRatesLoaded: !!$page.variables.labourRatesLoaded
        }));
      } catch (e) { /* non-fatal */ }

      await Actions.navigateToPage(context, {
        page: 'main-volume-version-history',
        params: {
          rateCardId:     rcId,
          rateCardNumber: ($page.variables.headerRecord && $page.variables.headerRecord.rateCardNumber) || ''
        }
      });
    }
  }

  return openVersionHistoryChain;
});
