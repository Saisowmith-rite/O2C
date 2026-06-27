/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /** Returns from the resource detail screen to the Timesheet page. */
  class tsdBackChain extends ActionChain {

    async run(context) {
      await Actions.navigateToPage(context, { page: 'main-accrual-timesheet' });
    }
  }

  return tsdBackChain;
});
