/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteSlabChain extends ActionChain {

    async run(context, { slabNo } = {}) {
      const { $page } = context;

      if (!slabNo) return;

      var slabs = JSON.parse(JSON.stringify($page.variables.currentSlabs || []));
      slabs = slabs.filter(function(s) { return s.slabNo !== slabNo; });

      for (var i = 0; i < slabs.length; i++) {
        slabs[i].slabNo = i + 1;
      }

      $page.variables.currentSlabs         = slabs;
      $page.variables.currentSlabsADP.data = slabs;
      $page.variables.isDirty              = true;

      var editNo = $page.variables.editingLineNo;
      if (editNo) {
        var lines = JSON.parse(JSON.stringify($page.variables.linesArray || []));
        for (var j = 0; j < lines.length; j++) {
          if (lines[j].lineNo === editNo) { lines[j].slabCount = slabs.length; break; }
        }
        $page.variables.linesArray    = lines;
        $page.variables.linesADP.data = lines;
      }
    }
  }

  return deleteSlabChain;
});
