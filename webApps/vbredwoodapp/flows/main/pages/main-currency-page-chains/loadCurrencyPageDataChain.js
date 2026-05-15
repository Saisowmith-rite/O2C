/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadCurrencyPageDataChain extends ActionChain {

    async run(context) {
      // Fetch countries first (builds countriesMap), then currencies
      await Actions.callChain(context, { chain: 'fetchCountriesLookupChain' });
      await Actions.callChain(context, { chain: 'fetchCurrenciesChain' });
    }
  }

  return loadCurrencyPageDataChain;
});
