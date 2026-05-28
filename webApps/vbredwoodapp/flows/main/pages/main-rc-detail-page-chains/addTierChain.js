/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class addTierChain extends ActionChain {

    async run(context, { direction } = {}) {
      const { $page } = context;

      if (!direction) return;

      var tiers = JSON.parse(JSON.stringify($page.variables.currentTiers || []));

      var maxNo = 0;
      for (var i = 0; i < tiers.length; i++) {
        if (tiers[i].direction === direction && tiers[i].tierNo > maxNo) {
          maxNo = tiers[i].tierNo;
        }
      }

      tiers.push({
        direction:         direction,
        tierNo:            maxNo + 1,
        tierKey:           direction + '-' + (maxNo + 1),
        tierLabel:         direction + ' Tier ' + (maxNo + 1),
        unitRateChangePct: null,
        tierUnitRate:      null,
        tierAmount:        null,
        volumeFrom:        null,
        volumeTo:          null
      });

      tiers.sort(function(a, b) {
        if (a.direction !== b.direction) return a.direction < b.direction ? -1 : 1;
        return a.tierNo - b.tierNo;
      });

      $page.variables.currentTiers         = tiers;
      $page.variables.currentTiersADP.data = tiers;
      $page.variables.isDirty              = true;
    }
  }

  return addTierChain;
});
