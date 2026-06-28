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

        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/getUomBillableHours',
          uriParams: { id: rcId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = (response.body.items || []).map(function(e, idx) {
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
