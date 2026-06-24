/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class adLoadChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var data = $page.variables.AD_DATA || {};
      var name = $page.variables.projectName;
      if (!name || !data[name]) {
        name = Object.keys(data)[0];
        $page.variables.projectName = name;
      }
      var p = data[name] || {};

      $page.variables.ad_projName = name;
      $page.variables.ad_projNum = p.projNum || '';
      $page.variables.ad_contract = p.contract || '';
      $page.variables.ad_opp = p.opp || '';
      $page.variables.ad_client = p.client || '';
      $page.variables.ad_currency = p.currency || '';
      $page.variables.ad_status = p.status || 'Draft';
      $page.variables.ad_month = p.month || '2026-06';
      $page.variables.ad_model = p.model || '';
      $page.variables.ad_modelKey = p.modelKey || 'tm';
      $page.variables.ad_calcRev = p.calcRev || '—';
      $page.variables.ad_milestoneRev = p.milestoneRev || '—';
      $page.variables.ad_resources = p.resources || 0;
      $page.variables.ad_pageTitle = 'Accrual Detail — ' + name;

      // Share array identity for the editable Capacity table
      var capRows = ($page.variables.capRows || []).map(function (r) { return Object.assign({}, r); });
      $page.variables.capRows = capRows;
      $page.variables.capRowsADP.data = capRows;

      await Actions.callChain(context, { chain: 'capRecalcChain' });
    }
  }

  return adLoadChain;
});
