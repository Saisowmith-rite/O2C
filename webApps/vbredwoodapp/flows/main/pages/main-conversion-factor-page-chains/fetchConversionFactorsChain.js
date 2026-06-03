/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchConversionFactorsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getConversionFactors'
        });

        if (response.ok) {
          var items = response.body.items || [];
          // Sort by created_on ascending
          items.sort(function(a, b) {
            return (a.created_on || '').localeCompare(b.created_on || '');
          });

          $page.variables.allConversionFactors = items;
          $page.variables.conversionFactorsADP.data = items;

          // Load all currency codes from the currencies master for the dialog dropdowns
          try {
            var currResp = await Actions.callRest(context, { endpoint: 'oc_masters/getCurrencies' });
            var currCodes = ((currResp.ok && currResp.body.items) || [])
              .map(function(c) { return c.currency_code; })
              .filter(function(c) { return !!c; });
            var unique = currCodes.filter(function(v, i, a) { return a.indexOf(v) === i; }).sort();
            var currOpts = unique.map(function(c) { return { value: c, label: c }; });
            $page.variables.currencyFromOptionsADP.data = currOpts;
            $page.variables.currencyToOptionsADP.data   = currOpts;
          } catch(e) {
            console.warn('[CF] Failed to load currency codes for dropdowns:', e);
          }
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to fetch conversion factors: ' + response.statusText,
            type: 'error',
            displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load conversion factors.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return fetchConversionFactorsChain;
});
