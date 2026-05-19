/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openEditLineChain extends ActionChain {

    async run(context, { lineNo } = {}) {
      const { $page } = context;

      if (!lineNo) return;

      var lines = $page.variables.linesArray || [];
      var line = null;
      for (var i = 0; i < lines.length; i++) {
        if (lines[i].lineNo === lineNo) {
          line = lines[i];
          break;
        }
      }
      if (!line) return;

      // Ensure the line's current unit appears in the LOV even if it is inactive.
      // lovActiveUnits only returns active units, so an inactive unit used by this
      // line would be missing — inject it temporarily so the select can display it.
      if (line.unitId && line.unitName) {
        var unitsData = $page.variables.unitsADP.data || [];
        var unitInLov = unitsData.some(function(u) {
          return Number(u.unit_id) === Number(line.unitId);
        });
        if (!unitInLov) {
          $page.variables.unitsADP.data = [{ unit_id: Number(line.unitId), unit_name: line.unitName }].concat(unitsData);
        }
      }

      $page.variables.editingLineNo = lineNo;
      $page.variables.currentLine = {
        lineNo: line.lineNo,
        itemId: line.itemId,
        itemName: line.itemName,
        unitId: line.unitId,
        unitName: line.unitName,
        rateType: line.rateType,
        rate: line.rate,
        fixedAmount: line.fixedAmount,
        mbgApplicable: line.mbgApplicable || 'No',
        mbgAmount: line.mbgAmount,
        deadbandApplicable: line.deadbandApplicable || 'No',
        deadbandType: line.deadbandType,
        baselineVolume: line.baselineVolume,
        upsidePct: line.upsidePct,
        downsidePct: line.downsidePct,
        arcUnitRate: line.arcUnitRate,
        rrcUnitRate: line.rrcUnitRate,
        revenueCalcFrom: line.revenueCalcFrom,
        quarterlyAdhoc: line.quarterlyAdhoc || 'No',
        effectiveStartDate: line.effectiveStartDate || null,
        effectiveEndDate: line.effectiveEndDate || null
      };

      // Load slabs
      var slabs = line.slabs || [];
      $page.variables.currentSlabs = JSON.parse(JSON.stringify(slabs));
      $page.variables.currentSlabsADP.data = JSON.parse(JSON.stringify(slabs));

      // Load tiers (add tierKey for ADP key)
      try { console.log('[openEdit] line.tiers (raw from linesArray):', JSON.stringify(line.tiers || [])); } catch(e) {}
      var tiers = (line.tiers || []).map(function(t) {
        var copy = JSON.parse(JSON.stringify(t));
        copy.tierKey = copy.direction + '-' + copy.tierNo;
        return copy;
      });
      try { console.log('[openEdit] tiers loaded into dialog:', JSON.stringify(tiers)); } catch(e) {}
      $page.variables.currentTiers = tiers;
      $page.variables.currentTiersADP.data = JSON.parse(JSON.stringify(tiers));

      $page.variables.lineDialogError    = '';
      $page.variables.lineSlabError      = '';
      $page.variables.lineStartDateError = '';
      $page.variables.lineEndDateError   = '';
      $page.variables.lineDateError      = '';
      $page.variables.lineStartDateMessages = [];
      $page.variables.lineEndDateMessages   = [];

      document.getElementById('lineDialog').open();
    }
  }

  return openEditLineChain;
});
