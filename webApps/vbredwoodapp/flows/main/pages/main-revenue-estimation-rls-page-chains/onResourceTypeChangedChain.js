/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class onResourceTypeChangedChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      /* Contractor is always Billable — enforce and lock the billing status. */
      if ($page.variables.newRls_resourceType === 'Contractor') {
        $page.variables.newRls_billingStatus = 'Billable';
      }

      /* Corp rate is type-specific: clear it whenever resource type changes so
         the field starts fresh (Contractor = manual entry, others = rate card lookup). */
      $page.variables.newRls_corpRate = '';
    }
  }

  return onResourceTypeChangedChain;
});
