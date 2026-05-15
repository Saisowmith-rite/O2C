/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteTierChain extends ActionChain {

    async run(context, { tierKey } = {}) {
      const { $page } = context;

      if (!tierKey) return;

      // Read from the shadow variable — cell writes go there via page helper
      var tiers = JSON.parse(JSON.stringify($page.variables.currentTiers || []));
      tiers = tiers.filter(function(t) { return t.tierKey !== tierKey; });

      // Renumber within each direction
      var arcNo = 0;
      var rrcNo = 0;
      for (var i = 0; i < tiers.length; i++) {
        if (tiers[i].direction === 'ARC') {
          arcNo++;
          tiers[i].tierNo = arcNo;
        } else {
          rrcNo++;
          tiers[i].tierNo = rrcNo;
        }
        tiers[i].tierKey = tiers[i].direction + '-' + tiers[i].tierNo;
      }

      $page.variables.currentTiers = tiers;
      $page.variables.currentTiersADP.data = tiers;
    }
  }

  return deleteTierChain;
});
