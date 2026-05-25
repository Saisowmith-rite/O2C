/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveLineToLocalChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        if (document.activeElement && typeof document.activeElement.blur === 'function') {
          document.activeElement.blur();
        }
      } catch (e) { /* no-op */ }
      await new Promise(function(resolve) { setTimeout(resolve, 0); });

      var cl = $page.variables.currentLine;
      var revenueModel = ($page.variables.headerRecord && $page.variables.headerRecord.revenueModel) || 'Volume';

      $page.variables.lineDialogError       = '';
      $page.variables.lineSlabError         = '';
      $page.variables.lineStartDateMessages = [];
      $page.variables.lineEndDateMessages   = [];

      function fail(msg) {
        $page.variables.lineDialogError = msg;
      }

      if (revenueModel === 'Milestone') { cl.rateType = 'Fixed Amount'; }

      if (!cl.itemId) { fail('Item is required.'); return; }
      if (revenueModel === 'Labor / T&M' && !cl.country) { fail('Country is required.'); return; }
      if (revenueModel !== 'Milestone' && !cl.unitId) { fail('UOM / Unit is required.'); return; }
      if (revenueModel !== 'Milestone' && revenueModel !== 'Labor / T&M' && !cl.rateType) { fail('Rate Type is required.'); return; }

      if (cl.effectiveStartDate && cl.effectiveEndDate) {
        if (new Date(cl.effectiveEndDate) <= new Date(cl.effectiveStartDate)) {
          $page.variables.lineEndDateMessages = [{ severity: 'error', summary: 'Invalid Date', detail: 'End Date must be after Start Date.' }];
          fail('Line End Date must be after Start Date.');
          return;
        }
      }

      var hdr = $page.variables.headerRecord;
      if (hdr && hdr.effectiveStartDate && hdr.effectiveEndDate) {
        if (cl.effectiveStartDate && new Date(cl.effectiveStartDate) < new Date(hdr.effectiveStartDate)) {
          $page.variables.lineStartDateMessages = [{ severity: 'error', summary: 'Out of Range', detail: 'Cannot be before Rate Card start (' + hdr.effectiveStartDate + ').' }];
          fail('Line Start Date cannot be before the Rate Card Effective Start Date (' + hdr.effectiveStartDate + ').');
          return;
        }
        if (cl.effectiveEndDate && new Date(cl.effectiveEndDate) > new Date(hdr.effectiveEndDate)) {
          $page.variables.lineEndDateMessages = [{ severity: 'error', summary: 'Out of Range', detail: 'Cannot be after Rate Card end (' + hdr.effectiveEndDate + ').' }];
          fail('Line End Date cannot be after the Rate Card Effective End Date (' + hdr.effectiveEndDate + ').');
          return;
        }
      }

      if (revenueModel !== 'Milestone' && cl.rateType === 'Flat' && (cl.rate === null || cl.rate === undefined)) {
        fail('Rate is required for Flat rate type.');
        return;
      }
      if ((revenueModel === 'Milestone' || cl.rateType === 'Fixed Amount') && (cl.fixedAmount === null || cl.fixedAmount === undefined)) {
        fail(revenueModel === 'Milestone' ? 'Amount is required.' : 'Fixed Amount is required.');
        return;
      }
      if (revenueModel === 'Volume' && (cl.rateType === 'Slab Incremental' || cl.rateType === 'Slab Bulk') && (!$page.variables.currentSlabs || $page.variables.currentSlabs.length === 0)) {
        fail('At least one slab is required for slab rate types.');
        return;
      }

      if (revenueModel === 'Volume' && (cl.rateType === 'Slab Incremental' || cl.rateType === 'Slab Bulk')) {
        var slabsToCheck = ($page.variables.currentSlabs || []).slice();
        slabsToCheck.sort(function(a, b) {
          var af = (a.volumeFrom !== null && a.volumeFrom !== undefined && a.volumeFrom !== '') ? Number(a.volumeFrom) : Infinity;
          var bf = (b.volumeFrom !== null && b.volumeFrom !== undefined && b.volumeFrom !== '') ? Number(b.volumeFrom) : Infinity;
          return af - bf;
        });
        for (var si = 0; si < slabsToCheck.length - 1; si++) {
          var curr = slabsToCheck[si];
          var next = slabsToCheck[si + 1];
          var currTo   = (curr.volumeTo   !== null && curr.volumeTo   !== undefined && curr.volumeTo   !== '') ? Number(curr.volumeTo)   : null;
          var nextFrom = (next.volumeFrom !== null && next.volumeFrom !== undefined && next.volumeFrom !== '') ? Number(next.volumeFrom) : null;
          if (currTo === null) {
            var m1 = 'Slab #' + curr.slabNo + ' has no Volume To — subsequent slabs would overlap.';
            $page.variables.lineSlabError = m1;
            fail(m1);
            return;
          }
          if (nextFrom !== null && nextFrom <= currTo) {
            var m2 = 'Slabs #' + curr.slabNo + ' and #' + next.slabNo + ' have overlapping volume ranges.';
            $page.variables.lineSlabError = m2;
            fail(m2);
            return;
          }
        }
      }

      if ((revenueModel === 'Volume' || revenueModel === 'Capacity') && cl.mbgApplicable === 'Yes' && (!cl.mbgAmount || cl.mbgAmount <= 0)) {
        fail('MBG Amount must be greater than 0.');
        return;
      }

      if (revenueModel === 'Volume' && cl.deadbandApplicable === 'Yes') {
        if (!cl.deadbandType) { fail('Deadband Type is required.'); return; }
        if (!cl.baselineVolume || cl.baselineVolume <= 0) { fail('Baseline Volume must be greater than 0.'); return; }
        if (!cl.upsidePct || cl.upsidePct <= 0) { fail('Upside % must be greater than 0.'); return; }
        if (!cl.downsidePct || cl.downsidePct <= 0) { fail('Downside % must be greater than 0.'); return; }
        if (cl.deadbandType === 'Flat') {
          if (cl.arcUnitRate === null || cl.arcUnitRate === undefined) { fail('ARC Unit Rate is required for Flat deadband.'); return; }
          if (cl.rrcUnitRate === null || cl.rrcUnitRate === undefined) { fail('RRC Unit Rate is required for Flat deadband.'); return; }
        }
        if ((cl.deadbandType === 'Tier Based' || cl.deadbandType === 'Tier Range Based') && (!$page.variables.currentTiers || $page.variables.currentTiers.length === 0)) {
          fail('At least one ARC/RRC tier is required.');
          return;
        }
      }

      var existingLines = $page.variables.linesArray || [];
      var editNo0       = $page.variables.editingLineNo;
      var newStart      = cl.effectiveStartDate ? new Date(cl.effectiveStartDate) : new Date('1900-01-01');
      var newEnd        = cl.effectiveEndDate   ? new Date(cl.effectiveEndDate)   : new Date('9999-12-31');

      for (var li = 0; li < existingLines.length; li++) {
        var ex = existingLines[li];
        if (editNo0 && ex.lineNo === editNo0) continue;
        var sameKey = revenueModel === 'Milestone'
          ? String(ex.itemId) === String(cl.itemId)
          : revenueModel === 'Labor / T&M'
            ? String(ex.itemId) === String(cl.itemId) && String(ex.country || '') === String(cl.country || '') && String(ex.unitId) === String(cl.unitId)
            : String(ex.itemId) === String(cl.itemId) && String(ex.unitId) === String(cl.unitId);
        if (!sameKey) continue;
        var exStart = ex.effectiveStartDate ? new Date(ex.effectiveStartDate) : new Date('1900-01-01');
        var exEnd   = ex.effectiveEndDate   ? new Date(ex.effectiveEndDate)   : new Date('9999-12-31');
        if (newStart <= exEnd && exStart <= newEnd) {
          fail(revenueModel === 'Milestone'
            ? 'Same milestone already exists for an overlapping period.'
            : revenueModel === 'Labor / T&M'
              ? 'Same Role-Country-UOM combination already exists for an overlapping period.'
              : 'Same Item-Unit combination already exists for an overlapping period.');
          return;
        }
      }

      var itemsData = $page.variables.itemsADP.data || [];
      cl.itemName = $page.functions.resolveItemName(itemsData, cl.itemId);
      if (revenueModel !== 'Milestone') {
        var unitsData = $page.variables.unitsADP.data || [];
        cl.unitName = $page.functions.resolveUnitName(unitsData, cl.unitId);
      }

      var liveSlabs = $page.variables.currentSlabs || [];
      var liveTiers = $page.variables.currentTiers || [];

      function toNum(v) {
        if (v === null || v === undefined || v === '') return null;
        var n = Number(v);
        return isNaN(n) ? null : n;
      }

      var lineObj = JSON.parse(JSON.stringify(cl));

      var isSlabType = revenueModel === 'Volume' && (lineObj.rateType === 'Slab Incremental' || lineObj.rateType === 'Slab Bulk');
      if (isSlabType) {
        lineObj.deadbandApplicable = 'No';
        lineObj.deadbandType       = null;
        lineObj.baselineVolume     = null;
        lineObj.upsidePct          = null;
        lineObj.downsidePct        = null;
        lineObj.arcUnitRate        = null;
        lineObj.rrcUnitRate        = null;
        lineObj.revenueCalcFrom    = null;
        lineObj.quarterlyAdhoc     = 'No';
      }

      lineObj.slabs = isSlabType
        ? JSON.parse(JSON.stringify(liveSlabs)).map(function(s) {
            return { slabNo: toNum(s.slabNo), volumeFrom: toNum(s.volumeFrom), volumeTo: toNum(s.volumeTo), slabRate: toNum(s.slabRate) };
          })
        : [];

      var wantsTiers = !isSlabType && lineObj.deadbandApplicable === 'Yes'
        && (lineObj.deadbandType === 'Tier Based' || lineObj.deadbandType === 'Tier Range Based');
      lineObj.tiers = wantsTiers
        ? JSON.parse(JSON.stringify(liveTiers)).map(function(t) {
            return {
              direction: t.direction, tierNo: toNum(t.tierNo), tierKey: t.tierKey,
              tierLabel: t.tierLabel, unitRateChangePct: toNum(t.unitRateChangePct),
              tierUnitRate: toNum(t.tierUnitRate), tierAmount: toNum(t.tierAmount),
              volumeFrom: toNum(t.volumeFrom), volumeTo: toNum(t.volumeTo)
            };
          })
        : [];
      lineObj.slabCount = lineObj.slabs.length;
      lineObj.tierCount = lineObj.tiers.length;

      $page.variables.currentSlabs = lineObj.slabs;
      $page.variables.currentTiers = lineObj.tiers;

      var lines = JSON.parse(JSON.stringify($page.variables.linesArray || []));
      var editNo = $page.variables.editingLineNo;

      if (editNo) {
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].lineNo === editNo) { lines[i] = lineObj; break; }
        }
      } else {
        lines.push(lineObj);
      }

      $page.variables.linesArray    = lines;
      $page.variables.linesADP.data = lines;

      document.getElementById('lineDialog').close();
      $page.variables.editingLineNo = null;

      $page.variables.lineSavedMessage = editNo
        ? 'Line ' + editNo + ' updated successfully.'
        : 'Line ' + lineObj.lineNo + ' added successfully.';
      document.getElementById('lineSavedDialog').open();
    }
  }

  return saveLineToLocalChain;
});
