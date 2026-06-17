/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadCorpRatePageDataChain extends ActionChain {

    async run(context) {
      // Load roles LOV, countries LOV, and rates in parallel
      await Promise.all([
        Actions.callChain(context, { chain: 'fetchCorpRolesLovChain' }),
        Actions.callChain(context, { chain: 'fetchCountriesLovChain' }),
        Actions.callChain(context, { chain: 'fetchCorpRatesChain' })
      ]);
    }
  }

  return loadCorpRatePageDataChain;
});
