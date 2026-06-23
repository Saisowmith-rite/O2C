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

      // Format an ISO date the same way the header displays it (app date format).
      var appFmt = (context.$application && context.$application.variables && context.$application.variables.appDateFormat) || null;
      function fmtD(d) {
        return ($page.functions && $page.functions.formatDateForDisplay) ? $page.functions.formatDateForDisplay(d, appFmt) : d;
      }

      var isMilestoneModel = revenueModel === 'Milestone' || revenueModel === 'Capacity';
      if (isMilestoneModel) { cl.rateType = 'Fixed Amount'; }

      if (isMilestoneModel) {
        if (!cl.itemName || cl.itemName.trim() === '') { fail('Milestone Name is required.'); return; }
        if (/[<>"`;]/.test(cl.itemName)) { fail('Milestone Name contains invalid characters. Characters < > " ` ; are not allowed.'); return; }
        if (!cl.effectiveEndDate) { fail('Target Date is required.'); return; }
        if (cl.fixedAmount === null || cl.fixedAmount === undefined) { fail('Value is required.'); return; }
        // Target Date must fall within the Rate Card header effective dates.
        var hdrM = $page.variables.headerRecord;
        if (hdrM && hdrM.effectiveStartDate && new Date(cl.effectiveEndDate) < new Date(hdrM.effectiveStartDate)) {
          $page.variables.lineEndDateMessages = [{ severity: 'error', summary: 'Out of Range', detail: 'Target Date cannot be before Rate Card start (' + fmtD(hdrM.effectiveStartDate) + ').' }];
          fail('Target Date cannot be before the Rate Card Effective Start Date (' + fmtD(hdrM.effectiveStartDate) + ').');
          return;
        }
        if (hdrM && hdrM.effectiveEndDate && new Date(cl.effectiveEndDate) > new Date(hdrM.effectiveEndDate)) {
          $page.variables.lineEndDateMessages = [{ severity: 'error', summary: 'Out of Range', detail: 'Target Date cannot be after Rate Card end (' + fmtD(hdrM.effectiveEndDate) + ').' }];
          fail('Target Date cannot be after the Rate Card Effective End Date (' + fmtD(hdrM.effectiveEndDate) + ').');
          return;
        }
      } else {
        if (!cl.itemId) { fail('Item is required.'); return; }
        // Volume: the unit is derived from the selected item (each item has one tagged unit).
        if (revenueModel !== 'Labor / T&M') {
          var itData  = ($page.variables.itemsADP && $page.variables.itemsADP.data) || [];
          var selItem = itData.find(function(i){ return Number(i.item_id) === Number(cl.itemId); });
          if (selItem && selItem.unit_id != null) {
            cl.unitId   = selItem.unit_id;
            cl.unitName = selItem.unit_name || cl.unitName || '';
          }
        }
        if (revenueModel === 'Labor / T&M' && !cl.country) { fail('Country is required.'); return; }
        if (revenueModel !== 'Labor / T&M' && !cl.unitId) { fail('Unit is required. Tag a Unit on this Item in Catalogue → Items.'); return; }
        if (revenueModel === 'Labor / T&M' && !cl.unitId) {
          var hdrUom   = ($page.variables.headerRecord && $page.variables.headerRecord.uom) || '';
          var uData    = ($page.variables.unitsADP && $page.variables.unitsADP.data) || [];
          for (var ui = 0; ui < uData.length; ui++) {
            if ((uData[ui].unit_name || '').toLowerCase() === hdrUom.toLowerCase()) {
              cl.unitId   = uData[ui].unit_id;
              cl.unitName = uData[ui].unit_name;
              break;
            }
          }
        }
        if (revenueModel !== 'Labor / T&M' && !cl.rateType) { fail('Rate Type is required.'); return; }
      }

      // SL 25: line-level effective dates are mandatory (non-milestone models).
      // When both are missing, show a single combined message.
      if (!isMilestoneModel) {
        var missingStart = !cl.effectiveStartDate;
        var missingEnd   = !cl.effectiveEndDate;
        if (missingStart) {
          $page.variables.lineStartDateMessages = [{ severity: 'error', summary: 'Required', detail: 'Effective Start Date is required.' }];
        }
        if (missingEnd) {
          $page.variables.lineEndDateMessages = [{ severity: 'error', summary: 'Required', detail: 'Effective End Date is required.' }];
        }
        if (missingStart && missingEnd) {
          fail('Effective Start Date and End Date are required.');
          return;
        }
        if (missingStart) { fail('Effective Start Date is required.'); return; }
        if (missingEnd)   { fail('Effective End Date is required.');   return; }
      }

      if (!isMilestoneModel && cl.effectiveStartDate && cl.effectiveEndDate) {
        if (new Date(cl.effectiveEndDate) <= new Date(cl.effectiveStartDate)) {
          $page.variables.lineEndDateMessages = [{ severity: 'error', summary: 'Invalid Date', detail: 'End Date must be after Start Date.' }];
          fail('Line End Date must be after Start Date.');
          return;
        }
      }

      if (!isMilestoneModel) {
        var hdr = $page.variables.headerRecord;
        if (hdr && hdr.effectiveStartDate && hdr.effectiveEndDate) {
          if (cl.effectiveStartDate && new Date(cl.effectiveStartDate) < new Date(hdr.effectiveStartDate)) {
            $page.variables.lineStartDateMessages = [{ severity: 'error', summary: 'Out of Range', detail: 'Cannot be before Rate Card start (' + fmtD(hdr.effectiveStartDate) + ').' }];
            fail('Line Start Date cannot be before the Rate Card Effective Start Date (' + fmtD(hdr.effectiveStartDate) + ').');
            return;
          }
          if (cl.effectiveEndDate && new Date(cl.effectiveEndDate) > new Date(hdr.effectiveEndDate)) {
            $page.variables.lineEndDateMessages = [{ severity: 'error', summary: 'Out of Range', detail: 'Cannot be after Rate Card end (' + fmtD(hdr.effectiveEndDate) + ').' }];
            fail('Line End Date cannot be after the Rate Card Effective End Date (' + fmtD(hdr.effectiveEndDate) + ').');
            return;
          }
        }
      }

      if (!isMilestoneModel && cl.rateType === 'Flat' && (cl.rate === null || cl.rate === undefined)) {
        fail('Rate is required for Flat rate type.');
        return;
      }
      if (!isMilestoneModel && cl.rateType === 'Fixed Amount' && (cl.fixedAmount === null || cl.fixedAmount === undefined)) {
        fail('Fixed Amount is required.');
        return;
      }
      if (!isMilestoneModel && revenueModel === 'Volume' && (cl.rateType === 'Slab Incremental' || cl.rateType === 'Slab Bulk') && (!$page.variables.currentSlabs || $page.variables.currentSlabs.length === 0)) {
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

      if (!isMilestoneModel && revenueModel === 'Volume' && cl.mbgApplicable === 'Yes' && (!cl.mbgAmount || cl.mbgAmount <= 0)) {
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
        // SL 14: each tier's unit-rate-change % must be a positive whole multiple
        // of the relevant deadband % (ARC → Upside %, RRC → Downside %).
        // All offending tiers are reported together rather than one at a time.
        if (cl.deadbandType === 'Tier Based' || cl.deadbandType === 'Tier Range Based') {
          var tiersForPct = $page.variables.currentTiers || [];
          var tierErrors  = [];
          for (var ti = 0; ti < tiersForPct.length; ti++) {
            var tier = tiersForPct[ti];
            var step = (tier.direction === 'ARC') ? Number(cl.upsidePct) : Number(cl.downsidePct);
            var pct  = Number(tier.unitRateChangePct);
            var deadbandLabel = (tier.direction === 'ARC') ? 'Upside Deadband %' : 'Downside Deadband %';
            if (tier.unitRateChangePct === null || tier.unitRateChangePct === undefined || tier.unitRateChangePct === '' || isNaN(pct) || pct <= 0) {
              tierErrors.push(tier.tierLabel + ': % Change must be greater than 0.');
              continue;
            }
            if (!step || step <= 0) {
              tierErrors.push(tier.tierLabel + ': ' + deadbandLabel + ' must be set before entering a % Change.');
              continue;
            }
            var ratio   = pct / step;
            var nearest = Math.round(ratio);
            if (nearest < 1 || Math.abs(ratio - nearest) > 1e-6) {
              tierErrors.push(tier.tierLabel + ': % Change (' + pct + ') must be a positive multiple of the ' + deadbandLabel + ' (' + step + ').');
            }
          }
          if (tierErrors.length > 0) {
            fail(tierErrors.join('\n'));
            return;
          }
        }
      }

      var existingLines = $page.variables.linesArray || [];
      var editNo0       = $page.variables.editingLineNo;
      var newStart      = cl.effectiveStartDate ? new Date(cl.effectiveStartDate) : new Date('1900-01-01');
      var newEnd        = cl.effectiveEndDate   ? new Date(cl.effectiveEndDate)   : new Date('9999-12-31');

      for (var li = 0; li < existingLines.length; li++) {
        var ex = existingLines[li];
        if (editNo0 && ex.lineNo === editNo0) continue;
        var sameKey = isMilestoneModel
          ? (ex.itemName || '').toLowerCase() === (cl.itemName || '').toLowerCase()
          : revenueModel === 'Labor / T&M'
            ? String(ex.itemId) === String(cl.itemId) && String(ex.country || '') === String(cl.country || '') && String(ex.unitId) === String(cl.unitId)
            : String(ex.itemId) === String(cl.itemId) && String(ex.unitId) === String(cl.unitId);
        if (!sameKey) continue;
        var exStart = ex.effectiveStartDate ? new Date(ex.effectiveStartDate) : new Date('1900-01-01');
        var exEnd   = ex.effectiveEndDate   ? new Date(ex.effectiveEndDate)   : new Date('9999-12-31');
        if (newStart <= exEnd && exStart <= newEnd) {
          fail(isMilestoneModel
            ? 'A milestone with this name already exists for an overlapping period.'
            : revenueModel === 'Labor / T&M'
              ? 'Same Role-Country-UOM combination already exists for an overlapping period.'
              : 'Same Item-Unit combination already exists for an overlapping period.');
          return;
        }
      }

      if (isMilestoneModel) {
        var estRev = Number(($page.variables.headerRecord && $page.variables.headerRecord.estimatedRevenue) || 0);
        if (estRev > 0) {
          var otherSum = existingLines.reduce(function(s, ex) {
            return (editNo0 && ex.lineNo === editNo0) ? s : s + (Number(ex.fixedAmount) || 0);
          }, 0);
          var newTotal = otherSum + (Number(cl.fixedAmount) || 0);
          if (newTotal > estRev + 0.001) {
            fail('Milestone total (' + newTotal.toLocaleString() + ') would exceed Estimated Revenue (' + estRev.toLocaleString() + ').');
            return;
          }
          cl.percentOfTotal = parseFloat(((Number(cl.fixedAmount) / estRev) * 100).toFixed(4));
        }
      }

      if (!isMilestoneModel) {
        var itemsData = $page.variables.itemsADP.data || [];
        cl.itemName = $page.functions.resolveItemName(itemsData, cl.itemId);
        var unitsData = $page.variables.unitsADP.data || [];
        cl.unitName = $page.functions.resolveUnitName(unitsData, cl.unitId);
        if (revenueModel === 'Labor / T&M' && !cl.unitName) {
          cl.unitName = ($page.variables.headerRecord && $page.variables.headerRecord.uom) || '';
        }
      }

      var liveSlabs = $page.variables.currentSlabs || [];
      var liveTiers = $page.variables.currentTiers || [];

      function toNum(v) {
        if (v === null || v === undefined || v === '') return null;
        var n = Number(v);
        return isNaN(n) ? null : n;
      }

      var lineObj = JSON.parse(JSON.stringify(cl));

      var isSlabType = !isMilestoneModel && revenueModel === 'Volume' && (lineObj.rateType === 'Slab Incremental' || lineObj.rateType === 'Slab Bulk');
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

      $page.variables.isCopiedLine = false;
      $page.variables.copiedLineNo = null;
      document.getElementById('lineDialog').close();
      $page.variables.editingLineNo = null;

      $page.variables.isDirty = true;

      if ($page.variables.rateCardId && $page.variables.isEditMode) {
        await Actions.callChain(context, { chain: 'saveRateCardChain' });
      } else {
        $page.variables.lineSavedMessage = editNo
          ? 'Line ' + editNo + ' updated — click “Save as Draft” to commit changes.'
          : 'Line ' + lineObj.lineNo + ' added — click “Save as Draft” to commit changes.';
        document.getElementById('lineSavedDialog').open();
      }
    }
  }

  return saveLineToLocalChain;
});
