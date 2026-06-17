/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class buildCorpRateSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rates = $page.variables.allCorpRates || [];

      var roleSet = {}, countrySet = {}, gradeSet = {}, currencySet = {},
          costMonthSet = {}, costHrSet = {}, marginSet = {}, revHrSet = {},
          effStartSet = {}, effEndSet = {}, statusSet = {};

      rates.forEach(function(r) {
        if (r.role_name)             roleSet[r.role_name]                         = true;
        if (r.country_name)          countrySet[r.country_name]                   = true;
        if (r.grade)                 gradeSet[r.grade]                            = true;
        if (r.currency_code)         currencySet[r.currency_code]                 = true;
        if (r.cost_per_month != null) costMonthSet[String(r.cost_per_month)]       = true;
        if (r.cost_per_hr    != null) costHrSet[String(r.cost_per_hr)]             = true;
        if (r.margin_pct     != null) marginSet[String(r.margin_pct)]              = true;
        if (r.revenue_rate_per_hr != null) revHrSet[String(r.revenue_rate_per_hr)] = true;
        if (r.effective_start_date)  effStartSet[r.effective_start_date]           = true;
        if (r.effective_end_date)    effEndSet[r.effective_end_date]               = true;
        if (r.status)                statusSet[r.status]                           = true;
      });

      function toOpts(set) { return Object.keys(set).sort().map(function(n) { return { value: n, label: n }; }); }
      function toNumOpts(set) {
        return Object.keys(set)
          .sort(function(a, b) { return parseFloat(a) - parseFloat(b); })
          .map(function(n) { return { value: parseFloat(n), label: n }; });
      }

      $page.variables.roleNameOptionsADP.data    = toOpts(roleSet);
      $page.variables.countryNameOptionsADP.data = toOpts(countrySet);
      $page.variables.gradeOptionsADP.data       = toOpts(gradeSet);
      $page.variables.currencyOptionsADP.data    = toOpts(currencySet);
      $page.variables.costMonthOptionsADP.data   = toNumOpts(costMonthSet);
      $page.variables.costHrOptionsADP.data      = toNumOpts(costHrSet);
      $page.variables.marginOptionsADP.data      = toNumOpts(marginSet);
      $page.variables.revHrOptionsADP.data       = toNumOpts(revHrSet);
      $page.variables.effStartOptionsADP.data    = toOpts(effStartSet);
      $page.variables.effEndOptionsADP.data      = toOpts(effEndSet);
      $page.variables.statusOptionsADP.data      = toOpts(statusSet);
    }
  }

  return buildCorpRateSmartFilterOptionsChain;
});
