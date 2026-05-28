/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class addSlabChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var slabs  = JSON.parse(JSON.stringify($page.variables.currentSlabs || []));
      var nextNo = slabs.length + 1;

      slabs.push({ slabNo: nextNo, volumeFrom: null, volumeTo: null, slabRate: null });

      $page.variables.currentSlabs         = slabs;
      $page.variables.currentSlabsADP.data = slabs;
      $page.variables.isDirty              = true;
    }
  }

  return addSlabChain;
});
