/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };

  class tsSelectProjectChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var name = $page.variables.selectedProjectName;
      var p = ($page.variables.TS_DATA || {})[name];

      if (!p) {
        $page.variables.tsRows = [];
        $page.variables.tsRowsADP.data = [];
        $page.variables.tsTotalDisplay = '';
        return;
      }

      $page.variables.ts_projId = p.id;
      $page.variables.ts_client = p.client;
      $page.variables.ts_opp = p.opp;
      $page.variables.ts_model = p.model;
      $page.variables.ts_currency = p.currency;
      $page.variables.ts_start = p.start;
      $page.variables.ts_end = p.end;
      $page.variables.tsCurrencySym = SYM[p.currency] || '';
      $page.variables.tsWorkingDays = p.workingDays || 21;
      $page.variables.tsToolbarTitle = 'Timesheet — Jun 2026 · ' + name;

      // Clone rows so edits don't permanently mutate the seed; share identity
      // between the plain array and the ADP for editable-cell binding.
      var rows = (p.rows || []).map(function (r) { return Object.assign({}, r); });
      $page.variables.tsRows = rows;
      $page.variables.tsRowsADP.data = rows;

      await Actions.callChain(context, { chain: 'tsRecalcChain' });
    }
  }

  return tsSelectProjectChain;
});
