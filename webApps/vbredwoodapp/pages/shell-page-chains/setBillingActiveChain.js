/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class setBillingActiveChain extends ActionChain {
    async run(context) {
      // Accordion toggle only — activeNav is set by navigateToPageChain on actual navigation
    }
  }

  return setBillingActiveChain;
});
