/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddLineDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var nextLineNo = ($page.variables.linesArray || []).length + 1;
      var revenueModel = ($page.variables.headerRecord && $page.variables.headerRecord.revenueModel) || 'Volume';
      var defaultRateType = (revenueModel === 'Milestone' || revenueModel === 'Capacity') ? 'Fixed Amount' : 'Flat';

      $page.variables.editingLineNo = null;
      $page.variables.currentLine = {
        lineNo: nextLineNo,
        itemId: null,
        itemName: '',
        unitId: null,
        unitName: '',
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
        effectiveEndDate: null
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

      document.getElementById('lineDialog').open();
    }
  }

  return openAddLineDialogChain;
});
