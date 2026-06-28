/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Moves the calendar one month back/forward (dir = -1 or +1, with year
   * wraparound) and reloads. The grid is generated for any month — it no longer
   * depends on seed data.
   */
  class ccMonthNavChain extends ActionChain {

    async run(context, { dir } = {}) {
      const { $page } = context;
      var step = Number(dir) || 0;
      var mo = $page.variables.ccMonth + step;
      var yr = $page.variables.ccYear;
      if (mo < 1) { mo = 12; yr -= 1; }
      else if (mo > 12) { mo = 1; yr += 1; }
      $page.variables.ccMonth = mo;
      $page.variables.ccYear = yr;
      await Actions.callChain(context, { chain: 'ccReloadChain' });
    }
  }

  return ccMonthNavChain;
});
