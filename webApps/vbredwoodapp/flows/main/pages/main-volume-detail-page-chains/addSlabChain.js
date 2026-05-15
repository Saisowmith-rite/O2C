/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class addSlabChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Read from the shadow variable — it's the source of truth (on-raw-value-changed
      // cell handlers write directly to $page.variables.currentSlabs via a page helper)
      var slabs = JSON.parse(JSON.stringify($page.variables.currentSlabs || []));
      var nextNo = slabs.length + 1;

      slabs.push({
        slabNo: nextNo,
        volumeFrom: null,
        volumeTo: null,
        slabRate: null
      });

      $page.variables.currentSlabs = slabs;
      $page.variables.currentSlabsADP.data = slabs;
    }
  }

  return addSlabChain;
});
