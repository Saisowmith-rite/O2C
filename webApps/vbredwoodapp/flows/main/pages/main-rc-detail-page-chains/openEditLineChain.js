/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditLineChain extends ActionChain {

    async run(context, { lineNo } = {}) {
      const { $page } = context;

      if (!lineNo) return;

      var lines = $page.variables.linesArray || [];
      var line  = null;
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].lineNo === lineNo) { line = lines[i]; break; }
      }
      if (!line) return;

      if (line.unitId && line.unitName) {
        var unitsData = $page.variables.unitsADP.data || [];
        var unitInLov = unitsData.some(function(u) { return Number(u.unit_id) === Number(line.unitId); });
        if (!unitInLov) {
          $page.variables.unitsADP.data = [{ unit_id: Number(line.unitId), unit_name: line.unitName }].concat(unitsData);
        }
      }

      $page.variables.editingLineNo = lineNo;
      $page.variables.currentLine = {
        lineNo:             line.lineNo,
        itemId:             line.itemId,
        itemName:           line.itemName,
        unitId:             line.unitId,
        unitName:           line.unitName,
        country:            line.country || null,
        signOffDefinition:  line.signOffDefinition || '',
        impact:             line.impact || '',
        rateType:           line.rateType,
        rate:               line.rate,
        fixedAmount:        line.fixedAmount,
        mbgApplicable:      line.mbgApplicable || 'No',
        mbgAmount:          line.mbgAmount,
        deadbandApplicable: line.deadbandApplicable || 'No',
        deadbandType:       line.deadbandType,
        baselineVolume:     line.baselineVolume,
        upsidePct:          line.upsidePct,
        downsidePct:        line.downsidePct,
        arcUnitRate:        line.arcUnitRate,
        rrcUnitRate:        line.rrcUnitRate,
        revenueCalcFrom:    line.revenueCalcFrom,
        quarterlyAdhoc:     line.quarterlyAdhoc || 'No',
        effectiveStartDate: line.effectiveStartDate || null,
        effectiveEndDate:   line.effectiveEndDate || null,
        percentOfTotal:     line.percentOfTotal !== undefined ? line.percentOfTotal : null,
        accrualStatus:      line.accrualStatus || null
      };

      var slabs = line.slabs || [];
      $page.variables.currentSlabs         = JSON.parse(JSON.stringify(slabs));
      $page.variables.currentSlabsADP.data = JSON.parse(JSON.stringify(slabs));

      var tiers = (line.tiers || []).map(function(t) {
        var copy = JSON.parse(JSON.stringify(t));
        copy.tierKey = copy.direction + '-' + copy.tierNo;
        return copy;
      });
      $page.variables.currentTiers         = tiers;
      $page.variables.currentTiersADP.data = JSON.parse(JSON.stringify(tiers));

      $page.variables.lineDialogError       = '';
      $page.variables.lineSlabError         = '';
      $page.variables.lineStartDateError    = '';
      $page.variables.lineEndDateError      = '';
      $page.variables.lineDateError         = '';
      $page.variables.lineStartDateMessages = [];
      $page.variables.lineEndDateMessages   = [];

      document.getElementById('lineDialog').open();
    }
  }

  return openEditLineChain;
});
