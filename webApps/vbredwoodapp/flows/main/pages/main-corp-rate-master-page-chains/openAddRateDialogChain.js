/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class openAddRateDialogChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.editingRateId = null;
      $page.variables.derivedGrade = '';
      $page.variables.newRateRecord = {
        role_id: null,
        country_id: null,
        currency_code: '',
        cost_per_month: null,
        cost_per_hr: null,
        margin_pct: null,
        revenue_rate_per_hr: null,
        effective_start_date: '',
        effective_end_date: ''
      };

      document.getElementById('addCorpRateDialog').open();
    }
  }

  return openAddRateDialogChain;
});
