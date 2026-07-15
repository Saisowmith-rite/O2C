/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };

  /**
   * vbEnter for the per-project accruals screen. Resolves the project header
   * (from the project master feed) and loads that project's accruals
   * (getAccrualsByProject). The table is empty until accruals are created.
   */
  class loadProjectAccrualsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const pk = $page.variables.projectId;
      if (pk == null) return;

      $page.variables.ap_projPk = pk;
      $page.variables.ap_projName = $page.variables.projectName || '';

      function money(sym, n) {
        if (n === null || n === undefined) return '—';
        return sym + Number(n).toLocaleString('en-US');
      }

      // 1. Project header from the master feed.
      let sym = '';
      try {
        const projRes = await Actions.callRest(context, { endpoint: 'oc_accrual/getAccrualProjects' });
        if (projRes.ok) {
          const p = (projRes.body.items || []).find(function (r) { return r.project_id === pk; });
          if (p) {
            $page.variables.ap_projNum = p.project_number || '';
            $page.variables.ap_projName = p.project_name || $page.variables.ap_projName;
            $page.variables.ap_client = p.customer_name || '';
            $page.variables.ap_opp = p.opportunity_name || '';
            $page.variables.ap_model = p.revenue_model || '';
            $page.variables.ap_currency = p.currency_code || '';
            $page.variables.ap_contract = p.contract_id || '';
            $page.variables.ap_start = p.project_start_date || '';
            $page.variables.ap_end = p.project_end_date || '';
            sym = SYM[p.currency_code] || '';
          }
        }
      } catch (e) { /* header stays from caller */ }

      // 2. This project's accruals.
      try {
        const accRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualsByProject',
          uriParams: { projectId: pk },
          queryParams: { nocache: Date.now() }
        });
        if (accRes.ok) {
          $page.variables.accrualsADP.data = (accRes.body.items || []).map(function (a) {
            return {
              accrual_id: a.accrual_id,
              accrual_number: a.accrual_number,
              period_label: a.period_label,
              period_year: a.period_year,
              period_month: a.period_month,
              revenue_model: a.revenue_model,
              currency: a.currency_code,
              status: a.status,
              revenue_disp: money(SYM[a.currency_code] || sym, a.total_calc_revenue),
              resources: a.total_resources
            };
          });
        } else {
          $page.variables.accrualsADP.data = [];
        }
      } catch (e) {
        if (e.name === 'AbortError') return;
        $page.variables.accrualsADP.data = [];
      }

      // 3. Year dropdown options for Create Accrual — span the project period,
      //    widened by a buffer year on each side so adjacent periods are pickable.
      (function buildYearOptions() {
        var now      = new Date();
        var curYear  = now.getFullYear();
        var startYr  = parseInt(($page.variables.ap_start || '').substring(0, 4), 10) || curYear;
        var endYr    = parseInt(($page.variables.ap_end   || '').substring(0, 4), 10) || curYear;
        var minYr    = Math.min(startYr, curYear) - 1;
        var maxYr    = Math.max(endYr,   curYear) + 1;

        var years = [];
        for (var y = minYr; y <= maxYr; y++) { years.push({ value: y, label: String(y) }); }
        $page.variables.caYearOptions.data = years;

        // Default the dropdowns to the current month/year (clamped to the option range).
        if ($page.variables.caYear == null) {
          $page.variables.caYear = (curYear >= minYr && curYear <= maxYr) ? curYear : startYr;
        }
        if ($page.variables.caMonth == null) {
          $page.variables.caMonth = now.getMonth() + 1;
        }
      })();
    }
  }

  return loadProjectAccrualsChain;
});
