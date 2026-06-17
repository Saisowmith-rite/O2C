/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fetchCountriesLovChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCountries',
          parameters: { q: '{"status":{"$eq":"Active"}}' }
        });

        if (resp.ok) {
          var countries = resp.body.items || [];
          var lovData = countries
            .filter(function(c) { return c.status === 'Active'; })
            .sort(function(a, b) { return (a.country_name || '').localeCompare(b.country_name || ''); })
            .map(function(c) { return { value: c.country_id, label: c.country_name }; });
          $page.variables.countriesLovADP.data = lovData;
        }
      } catch (err) {
        if (err.name !== 'AbortError') {
          await Actions.fireNotificationEvent(context, {
            summary: 'Warning',
            message: 'Could not load countries list: ' + (err.message || 'Unknown error'),
            type: 'warning', displayMode: 'transient'
          });
        }
      }
    }
  }

  return fetchCountriesLovChain;
});
