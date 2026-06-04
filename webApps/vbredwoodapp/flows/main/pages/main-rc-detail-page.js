/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  class MainRcDetailPage {

    getLaborRateColumns(uom) {
      var isHourly = (uom || '').toLowerCase() === 'hourly';
      var cols = [
        {"headerText": "Client Role",          "field": "itemName",           "template": "ltmRoleTemplate",        "sortable": "disabled"},
        {"headerText": "Country",              "field": "country",            "template": "ltmCountryTemplate",     "width": "110px", "sortable": "disabled"},
        {"headerText": "Effective Start Date", "field": "effectiveStartDate", "template": "ltmStartDateTemplate",   "width": "150px", "sortable": "disabled"},
        {"headerText": "Effective End Date",   "field": "effectiveEndDate",   "template": "ltmEndDateTemplate",     "width": "150px", "sortable": "disabled"},
        {"headerText": "UOM Bill Rate",        "template": "ltmBillRateTemplate",                                  "width": "120px", "sortable": "disabled"}
      ];
      if (!isHourly) {
        cols.push({"headerText": "UOM Billable Hours", "template": "ltmConvHoursTemplate", "width": "140px", "sortable": "disabled"});
      }
      cols.push({"headerText": "Bill Rate Per Hour", "template": "ltmRatePerHourTemplate", "width": "145px", "sortable": "disabled"});
      cols.push({"headerText": "Actions",            "template": "ltmActionsTemplate",     "width": "140px", "sortable": "disabled"});
      return cols;
    }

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
        opportunityName:    headerRecord.opportunityName,
        opportunityId:      headerRecord.opportunityId || '',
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
          accrualStatus:      line.accrualStatus || null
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
            var monthlyHours = 160;
            if (uomLower === 'monthly') {
              var entries = uomBillableEntries || [];
              var lineCountry = (line.country || '').toLowerCase();
              for (var bi = 0; bi < entries.length; bi++) {
                var ec = (entries[bi].country || '').toLowerCase();
                var eh = entries[bi].billableHours || entries[bi].billable_hours || 0;
                if (ec === lineCountry && eh > 0) { monthlyHours = eh; break; }
              }
            }
            if      (uomLower === 'hourly')       rph = parseFloat(billRate.toFixed(2));
            else if (uomLower === 'daily')        rph = parseFloat((billRate / 8).toFixed(2));
            else if (uomLower === 'weekly')       rph = parseFloat((billRate / 40).toFixed(2));
            else if (uomLower === 'fortnightly')  rph = parseFloat((billRate / 80).toFixed(2));
            else if (uomLower === 'monthly')      rph = parseFloat((billRate / monthlyHours).toFixed(2));
            else if (uomLower === 'yearly')       rph = parseFloat((billRate / 1920).toFixed(2));
          }
          linePayload.billRatePerHour     = rph;
          linePayload.conversionHours     = uomLower === 'monthly' ? monthlyHours : null;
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

    calcRatePerHourByName(rate, uomName) {
      if (rate === null || rate === undefined || !uomName) return null;
      var name = (uomName || '').toLowerCase();
      var r = Number(rate);
      if (isNaN(r)) return null;
      if (name === 'hourly')    return parseFloat(r.toFixed(2));
      if (name === 'daily')     return parseFloat((r / 8).toFixed(2));
      if (name === 'weekly')    return parseFloat((r / 40).toFixed(2));
      if (name === 'monthly')   return parseFloat((r / 160).toFixed(2));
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
      if (name === 'hourly')    return parseFloat(r.toFixed(2));
      if (name === 'daily')     return parseFloat((r / 8).toFixed(2));
      if (name === 'weekly')    return parseFloat((r / 40).toFixed(2));
      if (name === 'monthly')   return parseFloat((r / 160).toFixed(2));
      return null;
    }

    getConversionHours(unitName, country, uomBillableEntries) {
      var n = (unitName || '').toLowerCase();
      if (n === 'hourly')      return 1;
      if (n === 'daily')       return 8;
      if (n === 'weekly')      return 40;
      if (n === 'fortnightly') return 80;
      if (n === 'yearly')      return 1920;
      if (n === 'monthly') {
        var entries = uomBillableEntries || [];
        var lc = (country || '').toLowerCase();
        for (var i = 0; i < entries.length; i++) {
          var ec = (entries[i].country || '').toLowerCase();
          var eh = entries[i].billableHours || entries[i].billable_hours || 0;
          if (ec === lc && eh > 0) return eh;
        }
        return 160;
      }
      return '';
    }

    calcRatePerHourWithCountry(rate, unitName, country, uomBillableEntries) {
      var r = Number(rate);
      if (isNaN(r) || r === 0) return null;
      var n = (unitName || '').toLowerCase();
      if (n === 'hourly')      return parseFloat(r.toFixed(2));
      if (n === 'daily')       return parseFloat((r / 8).toFixed(2));
      if (n === 'weekly')      return parseFloat((r / 40).toFixed(2));
      if (n === 'fortnightly') return parseFloat((r / 80).toFixed(2));
      if (n === 'yearly')      return parseFloat((r / 1920).toFixed(2));
      if (n === 'monthly') {
        var entries = uomBillableEntries || [];
        var lc = (country || '').toLowerCase();
        var h = 160;
        for (var i = 0; i < entries.length; i++) {
          var ec = (entries[i].country || '').toLowerCase();
          var eh = entries[i].billableHours || entries[i].billable_hours || 0;
          if (ec === lc && eh > 0) { h = eh; break; }
        }
        return parseFloat((r / h).toFixed(2));
      }
      return null;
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
