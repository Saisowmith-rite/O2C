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
      }
    }
  }

  return onBillingStatusChangedChain;
});
