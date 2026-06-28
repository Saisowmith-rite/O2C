/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onBillingStatusChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Non-Billable resources must not contribute to revenue — force bill rate to 0.
      // Setting the variable triggers newRls_billRate.onValueChanged which recalculates headcount.
      if ($page.variables.newRls_billingStatus === 'Non-Billable') {
        $page.variables.newRls_billRate = '0';
      } else {
        // Transitioned back to Billable — the bill rate was zeroed out, so re-derive it
        // from the rate card (same lookup as selecting a Client Role). Clear it first so
        // the '0' doesn't survive when the lookup finds no match.
        $page.variables.newRls_billRate = '';
        await Actions.callChain(context, { chain: 'onClientRoleSelectedChain' });
      }
    }
  }

  return onBillingStatusChangedChain;
});
