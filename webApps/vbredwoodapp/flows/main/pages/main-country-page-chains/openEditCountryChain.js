/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditCountryChain extends ActionChain {

    async run(context, { countryId } = {}) {
      const { $page } = context;

      if (!countryId) return;

      var countries = $page.variables.allCountries || [];
      var row = countries.find(function(c) { return c.country_id === countryId; });
      if (!row) return;

      $page.variables.editingCountryId = countryId;
      $page.variables.newCountryRecord = {
        continent:      row.continent || '',
        country_name:   row.country_name || '',
        country_code:   row.country_code || '',
        effective_date: row.effective_date || null
      };
      document.getElementById('addCountryDialog').open();
    }
  }

  return openEditCountryChain;
});
