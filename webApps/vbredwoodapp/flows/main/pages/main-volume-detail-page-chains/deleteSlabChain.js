/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteSlabChain extends ActionChain {

    async run(context, { slabNo } = {}) {
      const { $page } = context;

      if (!slabNo) return;

      // Read from the shadow variable — cell writes go there via page helper
      var slabs = JSON.parse(JSON.stringify($page.variables.currentSlabs || []));
      slabs = slabs.filter(function(s) { return s.slabNo !== slabNo; });

      // Renumber
      for (var i = 0; i < slabs.length; i++) {
        slabs[i].slabNo = i + 1;
      }

      $page.variables.currentSlabs = slabs;
      $page.variables.currentSlabsADP.data = slabs;

      // Immediately reflect new slab count on the line being edited
      var editNo = $page.variables.editingLineNo;
      if (editNo) {
        var lines = JSON.parse(JSON.stringify($page.variables.linesArray || []));
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].lineNo === editNo) {
            lines[i].slabCount = slabs.length;
            break;
          }
        }
        $page.variables.linesArray = lines;
        $page.variables.linesADP.data = lines;
      }
    }
  }

  return deleteSlabChain;
});
