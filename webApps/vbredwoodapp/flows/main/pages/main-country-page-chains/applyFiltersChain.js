/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class applyFiltersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var src  = $page.variables.allCountries || [];
      var cont = $page.variables.filterContinent;
      var stat = $page.variables.filterStatus;

      var out = src.filter(function (row) {
        if (cont && row.continent !== cont) return false;
        if (stat && row.status !== stat) return false;
        return true;
      });

      $page.variables.countriesADP.data = out;
    }
  }

  return applyFiltersChain;
});
