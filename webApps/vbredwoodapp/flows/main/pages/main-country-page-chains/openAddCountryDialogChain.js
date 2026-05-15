/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddCountryDialogChain extends ActionChain {

    async run(context) {
      const { $page, $variables } = context;

      $variables.selectedCountryName = '';

      $page.variables.editingCountryId = null;
      $page.variables.newCountryRecord = { continent: '', country_name: '', country_code: '' };
      document.getElementById('addCountryDialog').open();

            $page.variables.countryErrorMessage = '';  // ← Add this line



    }
  }

  return openAddCountryDialogChain;
});
