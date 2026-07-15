/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class navigateToAdditionalInfoChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Distinct country names from the on-screen Labour Rates — this is the source of
      // truth for the COLA country dropdown and includes rows the user just added but
      // has not persisted yet (the DB fetch on the target page cannot see those).
      var labourCountries = [];
      try {
        var seen = {};
        ($page.variables.labourRatesData || []).forEach(function (r) {
          var c = (r && typeof r.country === 'string') ? r.country.trim() : '';
          if (c && !seen[c]) { seen[c] = true; labourCountries.push(c); }
        });
      } catch (e) { /* non-fatal */ }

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
        page: 'main-rc-additional-info',
        params: {
          rateCardId:             $page.variables.rateCardId || '',
          rateCardNumber:         $page.variables.headerRecord.rateCardNumber || '',
          uom:                    $page.variables.headerRecord.uom || '',
          labourCountries:        JSON.stringify(labourCountries),
          returnEstimationId:     $page.variables.returnEstimationId || null,
          returnEstimationNumber: $page.variables.returnEstimationNumber || ''
        }
      });
    }
  }

  return navigateToAdditionalInfoChain;
});
