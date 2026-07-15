/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadUomBillableChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        var cResp = await Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCountries' });
        if (cResp.ok) {
          var countryOpts = (cResp.body.items || []).map(function(c) {
            return { value: c.country_name, label: c.country_name };
          });
          $page.variables.countriesADP.data = countryOpts;
          $page.variables.countriesList     = countryOpts;
        }
      } catch (e) { /* no-op */ }

      try {
        var rcId = $page.variables.rateCardId;
        if (!rcId) {
          try {
            var savedStr = sessionStorage.getItem('rcUomBillableDraft');
            if (savedStr) {
              var savedEntries = JSON.parse(savedStr);
              if (savedEntries && savedEntries.length > 0) {
                $page.variables.uomBillableEntries = savedEntries;
              }
            }
          } catch (e) { /* no-op */ }
          return;
        }

        /* Actions.callRest cannot reliably resolve this endpoint — same class of
           issue worked around for getPnl, saveEstimation, apply-discount,
           adjust-revenue/save, saveUomBillableHours elsewhere in this app. */
        var response = await fetch(
          'https://ords-sit.rite.digital/ords/o2c_dev/oc/ratecards/' + rcId + '/billable-hours',
          { credentials: 'include', headers: { 'Accept': 'application/json' } }
        );

        if (!response.ok) {
          var errBody;
          try { errBody = await response.json(); } catch (e) { errBody = null; }
          throw new Error((errBody && errBody.error) || 'HTTP ' + response.status);
        }

        var responseBody = await response.json();
        var items = (responseBody.items || []).map(function(e, idx) {
          return { entryNo: idx + 1, country: e.country, billableHours: e.billable_hours };
        });

        if (items.length === 0) {
          items = [{ entryNo: 1, country: null, billableHours: null }];
        }

        $page.variables.uomBillableEntries  = items;
        $page.variables.uomBillableADP.data = items;

      } catch (err) {
        if (err.name === 'AbortError') return;
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadUomBillableChain;
});
