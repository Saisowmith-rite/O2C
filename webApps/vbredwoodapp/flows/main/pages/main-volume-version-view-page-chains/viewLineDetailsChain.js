/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class viewLineDetailsChain extends ActionChain {

    async run(context, { lineNo } = {}) {
      const { $page } = context;

      if (lineNo == null) return;

      var lines = $page.variables.linesArray || [];
      var row = null;
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].lineNo === lineNo) { row = lines[i]; break; }
      }
      if (!row) return;

      $page.variables.viewingLineNo = lineNo;
      $page.variables.currentLine = {
        lineNo:             row.lineNo,
        itemName:           row.itemName || '',
        unitName:           row.unitName || '',
        rateType:           row.rateType || '',
        rate:               row.rate,
        fixedAmount:        row.fixedAmount,
        mbgApplicable:      row.mbgApplicable || 'No',
        mbgAmount:          row.mbgAmount,
        deadbandApplicable: row.deadbandApplicable || 'No',
        deadbandType:       row.deadbandType,
        baselineVolume:     row.baselineVolume,
        upsidePct:          row.upsidePct,
        downsidePct:        row.downsidePct,
        arcUnitRate:        row.arcUnitRate,
        rrcUnitRate:        row.rrcUnitRate,
        revenueCalcFrom:    row.revenueCalcFrom,
        quarterlyAdhoc:     row.quarterlyAdhoc || 'No',
        effectiveStartDate: row.effectiveStartDate || null,
        effectiveEndDate:   row.effectiveEndDate || null
      };

      $page.variables.currentSlabsADP.data = row.slabs || [];
      $page.variables.currentTiersADP.data = row.tiers || [];

      document.getElementById('lineViewDialog').open();
    }
  }

  return viewLineDetailsChain;
});
