/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveLineToLocalChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      // Force any focused oj-input-text inside the dialog to commit its value.
      // oj-input-text only writes back to cell.row on blur — clicking "Update Line"
      // while focus is still in a cell leaves the typed value uncommitted.
      try {
        if (document.activeElement && typeof document.activeElement.blur === 'function') {
          document.activeElement.blur();
        }
      } catch (e) { /* no-op */ }
      // Yield one microtask so the blur-triggered writeback flushes into the ADP
      await new Promise(function(resolve) { setTimeout(resolve, 0); });

      var cl = $page.variables.currentLine;

      // Clear prior inline error and date highlights on every attempt
      $page.variables.lineDialogError      = '';
      $page.variables.lineSlabError        = '';
      $page.variables.lineStartDateMessages = [];
      $page.variables.lineEndDateMessages   = [];

      // Helper: show error inside the dialog and abort
      function fail(msg) {
        $page.variables.lineDialogError = msg;
      }

      // ── Validation ──
      if (!cl.itemId) {
        fail('Item is required.');
        return;
      }
      if (!cl.unitId) {
        fail('Unit is required.');
        return;
      }
      if (!cl.rateType) {
        fail('Rate Type is required.');
        return;
      }

      // Line-level date validation
      if (cl.effectiveStartDate && cl.effectiveEndDate) {
        if (new Date(cl.effectiveEndDate) <= new Date(cl.effectiveStartDate)) {
          $page.variables.lineEndDateMessages = [{ severity: 'error', summary: 'Invalid Date', detail: 'End Date must be after Start Date.' }];
          fail('Line End Date must be after Start Date.');
          return;
        }
      }

      // Line dates must fall within Rate Card header date range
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

      // Rate type-specific validation
      if (cl.rateType === 'Flat' && (cl.rate === null || cl.rate === undefined)) {
        fail('Rate is required for Flat rate type.');
        return;
      }
      if (cl.rateType === 'Fixed Amount' && (cl.fixedAmount === null || cl.fixedAmount === undefined)) {
        fail('Fixed Amount is required.');
        return;
      }
      if (cl.rateType === 'Fixed Amount' && cl.deadbandApplicable === 'Yes' && cl.deadbandType === 'Flat' && (cl.rate === null || cl.rate === undefined)) {
        fail('Rate is required when Rate Type is Fixed Amount and Deadband Type is Flat.');
        return;
      }
      if ((cl.rateType === 'Slab Incremental' || cl.rateType === 'Slab Bulk') && (!$page.variables.currentSlabs || $page.variables.currentSlabs.length === 0)) {
        fail('At least one slab is required for slab rate types.');
        return;
      }

      // Slab overlap validation — next slab must start strictly after previous slab ends
      if (cl.rateType === 'Slab Incremental' || cl.rateType === 'Slab Bulk') {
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
            var msg1 = 'Slab #' + curr.slabNo + ' has no Volume To — subsequent slabs would overlap. Please define an upper limit.';
            $page.variables.lineSlabError = msg1;
            fail(msg1);
            return;
          }
          if (nextFrom !== null && nextFrom <= currTo) {
            var msg2 = 'Slabs #' + curr.slabNo + ' and #' + next.slabNo + ' have overlapping volume ranges. Slab #' + next.slabNo + ' must start at ' + (currTo + 1) + ' or higher.';
            $page.variables.lineSlabError = msg2;
            fail(msg2);
            return;
          }
        }
      }

      // MBG validation (RULE-VB-T05)
      if (cl.mbgApplicable === 'Yes' && (!cl.mbgAmount || cl.mbgAmount <= 0)) {
        fail('MBG Amount must be greater than 0.');
        return;
      }

      // Deadband validation (RULE-VB-T06)
      if (cl.deadbandApplicable === 'Yes') {
        if (!cl.deadbandType) {
          fail('Deadband Type is required.');
          return;
        }
        if (!cl.baselineVolume || cl.baselineVolume <= 0) {
          fail('Baseline Volume must be greater than 0.');
          return;
        }
        if (!cl.upsidePct || cl.upsidePct <= 0) {
          fail('Upside % must be greater than 0.');
          return;
        }
        if (!cl.downsidePct || cl.downsidePct <= 0) {
          fail('Downside % must be greater than 0.');
          return;
        }
        if (cl.deadbandType === 'Flat') {
          if (cl.arcUnitRate === null || cl.arcUnitRate === undefined) {
            fail('ARC Unit Rate is required for Flat deadband.');
            return;
          }
          if (cl.rrcUnitRate === null || cl.rrcUnitRate === undefined) {
            fail('RRC Unit Rate is required for Flat deadband.');
            return;
          }
        }
        if ((cl.deadbandType === 'Tier Based' || cl.deadbandType === 'Tier Range Based') && (!$page.variables.currentTiers || $page.variables.currentTiers.length === 0)) {
          fail('At least one ARC/RRC tier is required.');
          return;
        }
      }

      // RULE-VB-T07: Same Item-Unit cannot appear in an overlapping period
      var existingLines = $page.variables.linesArray || [];
      var editNo0       = $page.variables.editingLineNo;
      var newStart      = cl.effectiveStartDate ? new Date(cl.effectiveStartDate) : new Date('1900-01-01');
      var newEnd        = cl.effectiveEndDate   ? new Date(cl.effectiveEndDate)   : new Date('9999-12-31');

      for (var li = 0; li < existingLines.length; li++) {
        var ex = existingLines[li];
        if (editNo0 && ex.lineNo === editNo0) continue;
        if (String(ex.itemId) !== String(cl.itemId) || String(ex.unitId) !== String(cl.unitId)) continue;
        var exStart = ex.effectiveStartDate ? new Date(ex.effectiveStartDate) : new Date('1900-01-01');
        var exEnd   = ex.effectiveEndDate   ? new Date(ex.effectiveEndDate)   : new Date('9999-12-31');
        if (newStart <= exEnd && exStart <= newEnd) {
          if (ex.rateType !== cl.rateType) {
            fail('Same Item-Unit already uses Rate Type "' + ex.rateType + '" for an overlapping period. Each Item-Unit must have a consistent rate type within the same period.');
          } else {
            fail('Same Item-Unit combination already exists for an overlapping period. A line with the same Item and Unit cannot be added twice for the same period.');
          }
          return;
        }
      }

      // ── Resolve names from LOV data ──
      var itemsData = $page.variables.itemsADP.data || [];
      var unitsData = $page.variables.unitsADP.data || [];
      cl.itemName = $page.functions.resolveItemName(itemsData, cl.itemId);
      cl.unitName = $page.functions.resolveUnitName(unitsData, cl.unitId);

      // ── Build line object ──
      // Read from the shadow arrays. In VBCS, `cell.row` inside oj-table templates is
      // a read-only proxy, so cell writebacks (both `value={{cell.row.x}}` and
      // `on-raw-value-changed` that assigns to `cell.row.x`) do NOT persist. Instead,
      // each cell's on-raw-value-changed handler calls $page.functions.updateSlabField /
      // updateTierField, which mutates these shadow arrays directly by slabNo / (direction,tierNo).
      var liveSlabs = $page.variables.currentSlabs || [];
      var liveTiers = $page.variables.currentTiers || [];

      try { console.log('[saveLine] liveSlabs:', JSON.stringify(liveSlabs)); } catch (e) {}
      try { console.log('[saveLine] liveTiers:', JSON.stringify(liveTiers)); } catch (e) {}

      // Coerce numeric cell values (oj-input-text stores strings even with virtual-keyboard="number")
      function toNum(v) {
        if (v === null || v === undefined || v === '') return null;
        var n = Number(v);
        return isNaN(n) ? null : n;
      }

      var lineObj = JSON.parse(JSON.stringify(cl));

      // RULE-VB-T04: slab rate types cannot carry deadband. Clear residual deadband
      // fields so a user switching from (e.g.) Flat+Deadband to Slab Incremental
      // doesn't leave stale values on the line object.
      var isSlabType = lineObj.rateType === 'Slab Incremental' || lineObj.rateType === 'Slab Bulk';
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

      // Slabs only apply to slab rate types; drop them otherwise
      lineObj.slabs = isSlabType
        ? JSON.parse(JSON.stringify(liveSlabs)).map(function(s) {
            return {
              slabNo:     toNum(s.slabNo),
              volumeFrom: toNum(s.volumeFrom),
              volumeTo:   toNum(s.volumeTo),
              slabRate:   toNum(s.slabRate)
            };
          })
        : [];

      // Tiers only apply when deadband is active AND tier-based
      var wantsTiers = !isSlabType
        && lineObj.deadbandApplicable === 'Yes'
        && (lineObj.deadbandType === 'Tier Based' || lineObj.deadbandType === 'Tier Range Based');
      lineObj.tiers = wantsTiers
        ? JSON.parse(JSON.stringify(liveTiers)).map(function(t) {
            return {
              direction:          t.direction,
              tierNo:             toNum(t.tierNo),
              tierKey:            t.tierKey,
              tierLabel:          t.tierLabel,
              unitRateChangePct:  toNum(t.unitRateChangePct),
              tierUnitRate:       toNum(t.tierUnitRate),
              tierAmount:         toNum(t.tierAmount),
              volumeFrom:         toNum(t.volumeFrom),
              volumeTo:           toNum(t.volumeTo)
            };
          })
        : [];
      lineObj.slabCount = lineObj.slabs.length;
      lineObj.tierCount = lineObj.tiers.length;

      // Keep shadow variables in sync with what we just committed
      $page.variables.currentSlabs = lineObj.slabs;
      $page.variables.currentTiers = lineObj.tiers;

      // ── Insert or Update ──
      var lines = JSON.parse(JSON.stringify($page.variables.linesArray || []));
      var editNo = $page.variables.editingLineNo;

      if (editNo) {
        for (var i = 0; i < lines.length; i++) {
          if (lines[i].lineNo === editNo) {
            lines[i] = lineObj;
            break;
          }
        }
      } else {
        lines.push(lineObj);
      }

      $page.variables.linesArray = lines;
      $page.variables.linesADP.data = lines;

      // Close dialog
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
