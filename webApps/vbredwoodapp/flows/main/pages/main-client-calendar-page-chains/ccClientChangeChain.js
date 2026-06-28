/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * When the client changes, reload the calendar. The calendar is maintained at
   * client + location level only — opportunity is not involved.
   */
  class ccClientChangeChain extends ActionChain {

    async run(context) {
      await Actions.callChain(context, { chain: 'ccReloadChain' });
    }
  }

  return ccClientChangeChain;
});
