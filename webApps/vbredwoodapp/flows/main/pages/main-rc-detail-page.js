/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime', 'ojs/ojcontext'], (DateTimeConverter, Context) => {
  'use strict';

  class MainRcDetailPage {

    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
    }

    buildPayload(headerRecord, linesArray, currentUser, uomBillableEntries) {
      function toNum(v) {
        if (v === null || v === undefined || v === '') return null;
        var n = Number(v);
        return isNaN(n) ? null : n;
      }

      var payload = {
        revenueModel:       headerRecord.revenueModel,
        clientId:           headerRecord.clientId,
        clientName:         headerRecord.clientName,
        opportunityName:    headerRecord.opportunityName || '',
        opportunityId:      headerRecord.opportunityId ? Number(headerRecord.opportunityId) : null,
        currencyCode:       headerRecord.currencyCode,
        contractNumber:     headerRecord.contractNumber || '',
        effectiveStartDate: headerRecord.effectiveStartDate || null,
        effectiveEndDate:   headerRecord.effectiveEndDate || null,
        uom:                headerRecord.uom || null,
        estimatedRevenue:   toNum(headerRecord.estimatedRevenue),
        contractStartDate:  headerRecord.contractStartDate || null,
        contractEndDate:    headerRecord.contractEndDate || null,
        createdBy:          currentUser,
        lines:              []
      };

      for (var i = 0; i < linesArray.length; i++) {
        var line = linesArray[i];
        var isSlab    = line.rateType === 'Slab Incremental' || line.rateType === 'Slab Bulk';
        var deadbandOn = !isSlab && line.deadbandApplicable === 'Yes';

        var linePayload = {
          lineNo:             line.lineNo,
          itemId:             line.itemId,
          itemName:           line.itemName || '',
          unitId:             line.unitId,
          unitName:           line.unitName || '',
          country:            line.country || null,
          location:           (line.location && line.location.length > 0) ? line.location.join(',') : null,
          signOffDefinition:  line.signOffDefinition || '',
          impact:             line.impact || '',
          rateType:           line.rateType,
          rate:               toNum(line.rate),
          fixedAmount:        toNum(line.fixedAmount),
          mbgApplicable:      line.mbgApplicable || 'No',
          mbgAmount:          toNum(line.mbgAmount),
          deadbandApplicable: isSlab ? 'No' : (line.deadbandApplicable || 'No'),
          deadbandType:       deadbandOn ? (line.deadbandType || null) : null,
          baselineVolume:     deadbandOn ? toNum(line.baselineVolume) : null,
          upsidePct:          deadbandOn ? toNum(line.upsidePct)       : null,
          downsidePct:        deadbandOn ? toNum(line.downsidePct)     : null,
          arcUnitRate:        deadbandOn ? toNum(line.arcUnitRate)     : null,
          rrcUnitRate:        deadbandOn ? toNum(line.rrcUnitRate)     : null,
          revenueCalcFrom:    deadbandOn ? (line.revenueCalcFrom || null) : null,
          quarterlyAdhoc:     deadbandOn ? (line.quarterlyAdhoc || 'No') : 'No',
          effectiveStartDate: line.effectiveStartDate || null,
          effectiveEndDate:   line.effectiveEndDate || null,
          percentOfTotal:     toNum(line.percentOfTotal),
          accrualStatus:      line.accrualStatus || ((headerRecord.revenueModel === 'Milestone' || headerRecord.revenueModel === 'Capacity') ? 'Pending' : null)
        };

        if (headerRecord.revenueModel === 'Capacity' || headerRecord.revenueModel === 'Milestone') {
          linePayload.milestoneName = line.itemName || '';
          linePayload.targetDate    = line.effectiveEndDate || null;
        }

        if (headerRecord.revenueModel === 'Labor / T&M') {
          linePayload.roleCatalogueId = line.itemId || null;
          linePayload.roleName        = line.itemName || '';
          linePayload.uom             = line.unitName || '';
          linePayload.uomBillRate     = toNum(line.rate);
          var uomLower = (line.unitName || '').toLowerCase();
          var billRate = toNum(line.rate);
          var rph = null;
          if (billRate !== null) {
            var periodHours = null;
            var uomEntries  = uomBillableEntries || [];
            var lineCountry = (line.country || '').toLowerCase();
            if (uomLower !== 'hourly') {
              var fallback = uomLower === 'daily' ? 8 : uomLower === 'weekly' ? 40 : uomLower === 'fortnightly' ? 80 : uomLower === 'monthly' ? 160 : 1920;
              periodHours = fallback;
              for (var bi = 0; bi < uomEntries.length; bi++) {
                var ec = (uomEntries[bi].country || '').toLowerCase();
                var eh = uomEntries[bi].billableHours || uomEntries[bi].billable_hours || 0;
                if (ec === lineCountry && eh > 0) { periodHours = eh; break; }
              }
            }
            if      (uomLower === 'hourly')  rph = parseFloat(billRate.toFixed(2));
            else                             rph = parseFloat((billRate / periodHours).toFixed(2));
          }
          linePayload.billRatePerHour     = rph;
          linePayload.conversionHours     = periodHours;
        }

        if (isSlab && line.slabs && line.slabs.length > 0) {
          linePayload.slabs = line.slabs.map(function(s) {
            return { slabNo: toNum(s.slabNo), volumeFrom: toNum(s.volumeFrom), volumeTo: toNum(s.volumeTo), slabRate: toNum(s.slabRate) };
          });
        }

        var tiersApply = deadbandOn && (line.deadbandType === 'Tier Based' || line.deadbandType === 'Tier Range Based');
        if (tiersApply && line.tiers && line.tiers.length > 0) {
          linePayload.tiers = line.tiers.map(function(t) {
            var pct = toNum(t.unitRateChangePct);
            return {
              direction:         t.direction,
              tierNo:            toNum(t.tierNo),
              tierLabel:         t.tierLabel,
              unitRateChangePct: pct === null ? 0 : pct,
              tierUnitRate:      toNum(t.tierUnitRate),
              tierAmount:        toNum(t.tierAmount),
              volumeFrom:        toNum(t.volumeFrom),
              volumeTo:          toNum(t.volumeTo)
            };
          });
        }

        payload.lines.push(linePayload);
      }

      return payload;
    }

    getDateExample(appDateFormat) {
      if (appDateFormat === 'dd/MM/yyyy')  return 'e.g. 31/12/2026';
      if (appDateFormat === 'yyyy-MM-dd')  return 'e.g. 2026-12-31';
      if (appDateFormat === 'dd-MMM-yyyy') return 'e.g. 31-Dec-2026';
      return 'e.g. 12/31/2026';
    }

    // Editability locks for an Approved rate card: header + most line fields are
    // read-only; only existing-line end/target dates stay editable, and new lines
    // (editingLineNo null) remain fully editable. Cancelled is fully editable
    // (RF-sl-33) and re-submittable, like Draft.
    hdrLocked(isEditMode, status) {
      return !!isEditMode && status === 'Approved';
    }
    lineLocked(isEditMode, status, editingLineNo) {
      return !!isEditMode && status === 'Approved' && !!editingLineNo;
    }
    lineEndLocked() {
      return false;   // end/target date is never locked (Cancelled is editable; Approved allows it)
    }

    // Validate the header oj-validation-group (id="tracker"). When invalid, reveal the
    // inline messages under each field and focus the first invalid one. Returns true when valid.
    checkValidationGroup(trackerId) {
      var tracker = document.getElementById(trackerId || 'tracker');
      if (!tracker) return true;
      if (tracker.valid === 'valid') return true;
      tracker.showMessages();
      Context.getPageContext().getBusyContext().whenReady().then(function () {
        tracker.focusOn('@firstInvalidShown');
      });
      return false;
    }

    // Derived unit name for the selected item (each item has one tagged unit).
    // Reactive: re-evaluates whenever currentLine.itemId or itemsADP.data changes.
    unitNameForItem(itemId, items) {
      if (itemId === null || itemId === undefined || itemId === '') { return ''; }
      var list = items || [];
      for (var i = 0; i < list.length; i++) {
        if (Number(list[i].item_id) === Number(itemId)) { return list[i].unit_name || ''; }
      }
      return '';
    }

    // Returns the first blocking submit-validation message, or '' when valid.
    // Mirrors saveAndSubmitChain so the same rules can run BEFORE the confirm dialog.
    // estRevInfo (optional) is $page.variables.estimationRevenueInfo — the linked
    // Estimation's date range, used for the Spec 4.8 Req 4 milestone-date check.
    firstSubmitValidationError(hdr, lines, estRevInfo) {
      hdr = hdr || {}; lines = lines || [];
      if (!hdr.revenueModel) return 'Revenue Model is required.';
      if (!hdr.clientId) return 'Client is required.';
      if (!hdr.opportunityName || !hdr.opportunityName.trim()) return 'Opportunity is required.';
      if (!hdr.currencyCode) return 'Currency is required.';
      if (!hdr.effectiveStartDate) return 'Effective Start Date is required.';
      if (!hdr.effectiveEndDate) return 'Effective End Date is required.';
      var s = new Date(hdr.effectiveStartDate), e = new Date(hdr.effectiveEndDate);
      if (e <= s) return 'Effective End Date must be after Effective Start Date.';
      var today = new Date(), threeMoAgo = new Date(today.getFullYear(), today.getMonth() - 3, today.getDate());
      if (s < threeMoAgo) return 'Effective Start Date cannot be more than 3 months in the past.';
      if (lines.length === 0) return 'At least one line is required.';
      if (hdr.revenueModel === 'Capacity' || hdr.revenueModel === 'Milestone') {
        var sum = lines.reduce(function(a, l){ return a + (Number(l.fixedAmount) || 0); }, 0);
        var est = Number(hdr.estimatedRevenue) || 0;
        if (Math.abs(sum - est) > 0.001) return 'Milestone values must sum to Estimated Revenue (' + est.toLocaleString() + '). Current sum: ' + sum.toLocaleString() + '.';
        var names = lines.map(function(l){ return (l.itemName || '').trim().toLowerCase(); });
        if (names.some(function(n, i){ return n && names.indexOf(n) !== i; })) return 'Milestone names must be unique.';
        // Spec 4.8 Req 4: every milestone Target Date must fall within the linked
        // Estimation's date range, else Estimation submission cannot proceed.
        if (estRevInfo && estRevInfo.linked && estRevInfo.startDate && estRevInfo.endDate) {
          var estS = new Date(estRevInfo.startDate), estE = new Date(estRevInfo.endDate);
          for (var mi = 0; mi < lines.length; mi++) {
            var ln = lines[mi];
            if (!ln.effectiveEndDate) continue;
            var td = new Date(ln.effectiveEndDate);
            if (td < estS || td > estE) {
              return 'Milestone "' + (ln.itemName || 'Untitled') + '" Target Date must fall within the Estimation dates (' +
                this.formatDateForDisplay(estRevInfo.startDate) + ' - ' + this.formatDateForDisplay(estRevInfo.endDate) + ').';
            }
          }
        }
      }
      return '';
    }

    // Live (unsaved-edits-included) sum of milestone Values — Spec 4.8 Req 2/3.
    milestoneLiveSum(lines) {
      return (lines || []).reduce(function(s, l) { return s + (Number(l.fixedAmount) || 0); }, 0);
    }

    // Delta between the RC's live milestone total and the linked Estimation's Gross
    // Revenue — Spec 4.8 Req 3. Positive means the RC total exceeds the Estimation.
    milestoneRevenueDelta(lines, estimationGrossRevenue) {
      return this.milestoneLiveSum(lines) - (Number(estimationGrossRevenue) || 0);
    }

    formatDateForDisplay(isoDateStr, appDateFormat) {
      if (!isoDateStr) return '';
      var d = new Date(isoDateStr + 'T00:00:00');
      if (isNaN(d.getTime())) return isoDateStr;
      var day   = String(d.getDate()).padStart(2, '0');
      var month = String(d.getMonth() + 1).padStart(2, '0');
      var year  = d.getFullYear();
      var months = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
      var fmt = appDateFormat || 'MM/dd/yyyy';
      if (fmt === 'dd/MM/yyyy')   return day + '/' + month + '/' + year;
      if (fmt === 'yyyy-MM-dd')   return year + '-' + month + '-' + day;
      if (fmt === 'dd-MMM-yyyy')  return day + '-' + months[d.getMonth()] + '-' + year;
      return month + '/' + day + '/' + year;
    }

    // Labour Rate dialog effective dates must sit inside the rate card header's
    // effective range (same rules the line dialog enforces in saveLineToLocalChain).
    // Returns { startMsgs, endMsgs } for the two fields' messages-custom.
    validateLabourRateDates(effStart, effEnd, hdr, appFmt) {
      var startMsgs = [];
      var endMsgs   = [];
      var self = this;
      function fmtD(d) { return self.formatDateForDisplay(d, appFmt); }
      if (effStart && effEnd && new Date(effEnd) <= new Date(effStart)) {
        endMsgs.push({ severity: 'error', summary: 'Invalid Date', detail: 'End Date must be after Start Date.' });
      }
      if (hdr && hdr.effectiveStartDate && effStart && new Date(effStart) < new Date(hdr.effectiveStartDate)) {
        startMsgs.push({ severity: 'error', summary: 'Out of Range', detail: 'Cannot be before Rate Card start (' + fmtD(hdr.effectiveStartDate) + ').' });
      }
      if (hdr && hdr.effectiveEndDate && effStart && new Date(effStart) > new Date(hdr.effectiveEndDate)) {
        startMsgs.push({ severity: 'error', summary: 'Out of Range', detail: 'Cannot be after Rate Card end (' + fmtD(hdr.effectiveEndDate) + ').' });
      }
      if (hdr && hdr.effectiveEndDate && effEnd && new Date(effEnd) > new Date(hdr.effectiveEndDate)) {
        endMsgs.push({ severity: 'error', summary: 'Out of Range', detail: 'Cannot be after Rate Card end (' + fmtD(hdr.effectiveEndDate) + ').' });
      }
      return { startMsgs: startMsgs, endMsgs: endMsgs };
    }

    calcRatePerHourByName(rate, uomName) {
      if (rate === null || rate === undefined || !uomName) return null;
      var name = (uomName || '').toLowerCase();
      var r = Number(rate);
      if (isNaN(r)) return null;
      if (name === 'hourly')       return parseFloat(r.toFixed(2));
      if (name === 'daily')        return parseFloat((r / 8).toFixed(2));
      if (name === 'weekly')       return parseFloat((r / 40).toFixed(2));
      if (name === 'fortnightly')  return parseFloat((r / 80).toFixed(2));
      if (name === 'monthly')      return parseFloat((r / 160).toFixed(2));
      if (name === 'yearly')       return parseFloat((r / 1920).toFixed(2));
      return null;
    }

    calcRatePerHour(rate, unitId, unitsData) {
      if (rate === null || rate === undefined || !unitId || !unitsData) return null;
      var unit = null;
      for (var i = 0; i < unitsData.length; i++) {
        if (unitsData[i].unit_id === unitId) { unit = unitsData[i]; break; }
      }
      if (!unit) return null;
      var name = (unit.unit_name || '').toLowerCase();
      var r = Number(rate);
      if (name === 'hourly')       return parseFloat(r.toFixed(2));
      if (name === 'daily')        return parseFloat((r / 8).toFixed(2));
      if (name === 'weekly')       return parseFloat((r / 40).toFixed(2));
      if (name === 'fortnightly')  return parseFloat((r / 80).toFixed(2));
      if (name === 'monthly')      return parseFloat((r / 160).toFixed(2));
      if (name === 'yearly')       return parseFloat((r / 1920).toFixed(2));
      return null;
    }

    getConversionHours(unitName, country, uomBillableEntries) {
      var n = (unitName || '').toLowerCase();
      if (n === 'hourly')  return 1;
      var fallback = n === 'daily' ? 8 : n === 'weekly' ? 40 : n === 'fortnightly' ? 80 : n === 'monthly' ? 160 : 1920;
      var entries = uomBillableEntries || [];
      var lc = (country || '').toLowerCase();
      for (var i = 0; i < entries.length; i++) {
        var ec = (entries[i].country || '').toLowerCase();
        var eh = entries[i].billableHours || entries[i].billable_hours || 0;
        if (ec === lc && eh > 0) return eh;
      }
      return fallback;
    }

    calcRatePerHourWithCountry(rate, unitName, country, uomBillableEntries) {
      var r = Number(rate);
      if (isNaN(r) || r === 0) return null;
      var n = (unitName || '').toLowerCase();
      if (n === 'hourly') return parseFloat(r.toFixed(2));
      var fallback = n === 'daily' ? 8 : n === 'weekly' ? 40 : n === 'fortnightly' ? 80 : n === 'monthly' ? 160 : 1920;
      var entries = uomBillableEntries || [];
      var lc = (country || '').toLowerCase();
      var h = fallback;
      for (var i = 0; i < entries.length; i++) {
        var ec = (entries[i].country || '').toLowerCase();
        var eh = entries[i].billableHours || entries[i].billable_hours || 0;
        if (ec === lc && eh > 0) { h = eh; break; }
      }
      return parseFloat((r / h).toFixed(2));
    }

    resolveItemName(itemsData, itemId) {
      for (var i = 0; i < itemsData.length; i++) {
        if (itemsData[i].item_id === itemId) return itemsData[i].item_name;
      }
      return '';
    }

    resolveUnitName(unitsData, unitId) {
      for (var i = 0; i < unitsData.length; i++) {
        if (unitsData[i].unit_id === unitId) return unitsData[i].unit_name;
      }
      return '';
    }

    resolveCustomerName(customersData, customerId) {
      for (var i = 0; i < customersData.length; i++) {
        if (customersData[i].customer_id === customerId) return customersData[i].customer_name;
      }
      return '';
    }

    updateSlabField(slabsArray, slabNo, fieldName, value) {
      if (!slabsArray) return;
      for (var i = 0; i < slabsArray.length; i++) {
        if (slabsArray[i].slabNo === slabNo) {
          slabsArray[i][fieldName] = value;
          return;
        }
      }
    }

    updateTierField(tiersArray, direction, tierNo, fieldName, value) {
      if (!tiersArray) return;
      for (var i = 0; i < tiersArray.length; i++) {
        if (tiersArray[i].direction === direction && tiersArray[i].tierNo === tierNo) {
          tiersArray[i][fieldName] = value;
          return;
        }
      }
    }
  }

  return MainRcDetailPage;
});
