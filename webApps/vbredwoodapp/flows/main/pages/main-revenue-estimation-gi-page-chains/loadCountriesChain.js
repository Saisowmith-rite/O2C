/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /*
   * Populates gi_countries (the LOV feeding the "Applicable Countries"
   * oj-combobox-many) from the Country master — the same data source as the
   * Country configuration page (oc_masters/getCountries). Active countries only,
   * sorted by name.
   */
  class loadCountriesChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCountries'
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = (response.body && response.body.items) || [];

        var opts = items
          .filter(function (c) {
            return String(c.status || '').toLowerCase() === 'active';
          })
          .map(function (c) {
            return { value: c.country_name, label: c.country_name };
          });

        opts.sort(function (a, b) {
          return (a.label || '').localeCompare(b.label || '');
        });

        $page.variables.gi_countries = opts;

      } catch (err) {
        if (err && err.name === 'AbortError') return;
        console.error('[loadCountries] failed:', err && (err.message || err));
      }
    }
  }

  return loadCountriesChain;
});
