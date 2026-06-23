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

      var revenueModel = ($page.variables.headerRecord && $page.variables.headerRecord.revenueModel) || 'Volume';
      if (revenueModel === 'Labor / T&M') {
        var clientId = ($page.variables.headerRecord && $page.variables.headerRecord.clientId) || null;
        try {
          var rolesResp = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/listRoleCatalogue',
            queryParams: Object.assign({ status: 'Active' }, clientId ? { client_id: clientId } : {})
          });
          if (rolesResp.ok) {
            var roles = (rolesResp.body && rolesResp.body.items) || [];
            var activeRoles = roles.map(function(r) {
              return { item_id: r.role_id, item_name: r.role_name };
            });
            // Always include the existing line's role even if it is now inactive
            if (line.itemId && line.itemName) {
              var existsInList = activeRoles.some(function(r) { return Number(r.item_id) === Number(line.itemId); });
              if (!existsInList) {
                activeRoles = [{ item_id: Number(line.itemId), item_name: line.itemName }].concat(activeRoles);
              }
            }
            $page.variables.itemsADP.data = activeRoles;
          }
        } catch (e) {
          if (line.itemId && line.itemName) {
            var itemInLov = ($page.variables.itemsADP.data || []).some(function(itm) { return Number(itm.item_id) === Number(line.itemId); });
            if (!itemInLov) {
              $page.variables.itemsADP.data = [{ item_id: Number(line.itemId), item_name: line.itemName }].concat($page.variables.itemsADP.data || []);
            }
          }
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
        location:           Array.isArray(line.location) ? line.location : [],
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

      $page.variables.lineDialogReady = false;
      document.getElementById('lineDialog').open();
      setTimeout(function() { $page.variables.lineDialogReady = true; }, 500);
    }
  }

  return openEditLineChain;
});
