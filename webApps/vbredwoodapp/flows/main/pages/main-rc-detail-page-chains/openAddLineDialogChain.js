/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddLineDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var nextLineNo = ($page.variables.linesArray || []).length + 1;
      var revenueModel = ($page.variables.headerRecord && $page.variables.headerRecord.revenueModel) || 'Volume';
      var defaultRateType = (revenueModel === 'Milestone' || revenueModel === 'Capacity') ? 'Fixed Amount' : 'Flat';

      var autoUnitId = null;
      var autoUnitName = '';
      if (revenueModel === 'Labor / T&M') {
        var headerUom = ($page.variables.headerRecord && $page.variables.headerRecord.uom) || '';
        var unitsData = ($page.variables.unitsADP && $page.variables.unitsADP.data) || [];
        for (var u = 0; u < unitsData.length; u++) {
          if ((unitsData[u].unit_name || '').toLowerCase() === headerUom.toLowerCase()) {
            autoUnitId   = unitsData[u].unit_id;
            autoUnitName = unitsData[u].unit_name;
            break;
          }
        }
      }

      if (revenueModel === 'Labor / T&M') {
        var clientId = ($page.variables.headerRecord && $page.variables.headerRecord.clientId) || null;
        try {
          var rolesResp = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/listRoleCatalogue',
            queryParams: clientId ? { client_id: clientId } : {}
          });
          if (rolesResp.ok) {
            var roles = (rolesResp.body && rolesResp.body.items) || [];
            $page.variables.itemsADP.data = roles
              .filter(function(r) { return (r.status || '').toLowerCase() === 'active'; })
              .map(function(r) { return { item_id: r.role_id, item_name: r.role_name }; });
          }
        } catch (e) { /* non-fatal — dropdown will be empty */ }
      }

      $page.variables.editingLineNo = null;
      $page.variables.currentLine = {
        lineNo: nextLineNo,
        itemId: null,
        itemName: '',
        unitId: autoUnitId,
        unitName: autoUnitName,
        country: null,
        signOffDefinition: '',
        impact: '',
        rateType: defaultRateType,
        rate: null,
        fixedAmount: null,
        mbgApplicable: 'No',
        mbgAmount: null,
        deadbandApplicable: 'No',
        deadbandType: null,
        baselineVolume: null,
        upsidePct: null,
        downsidePct: null,
        arcUnitRate: null,
        rrcUnitRate: null,
        revenueCalcFrom: null,
        quarterlyAdhoc: 'No',
        effectiveStartDate: null,
        effectiveEndDate: null,
        percentOfTotal: null,
        accrualStatus: null
      };
      $page.variables.currentSlabs         = [];
      $page.variables.currentSlabsADP.data = [];
      $page.variables.currentTiers         = [];
      $page.variables.currentTiersADP.data = [];
      $page.variables.lineDialogError       = '';
      $page.variables.lineSlabError         = '';
      $page.variables.lineStartDateMessages = [];
      $page.variables.lineEndDateMessages   = [];
      $page.variables.lineStartDateError    = '';
      $page.variables.lineEndDateError      = '';

      $page.variables.lineDialogReady = false;
      document.getElementById('lineDialog').open();
      setTimeout(function() { $page.variables.lineDialogReady = true; }, 500);
    }
  }

  return openAddLineDialogChain;
});
