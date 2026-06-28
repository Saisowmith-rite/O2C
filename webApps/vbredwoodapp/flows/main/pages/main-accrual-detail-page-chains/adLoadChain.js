/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };

  function modelKeyOf(m) {
    if (!m) return 'tm';
    if (m === 'Capacity') return 'capacity';
    if (m === 'Milestone') return 'milestone';
    if (m === 'Volume') return 'volume';
    return 'tm'; // T&M / Labor / Labor / T&M
  }

  /**
   * Loads one accrual's detail from ORDS. The page is opened with a projectName,
   * so we resolve the accrual via the list, then pull header + per-resource lines
   * + milestone snapshot + BTG and map them onto the model-specific grids the
   * screen already binds to (mirrors the Redwood prototype: T&M / Capacity /
   * Milestone / Volume tabs).
   */
  class adLoadChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const accrualId = $page.variables.accrualId;
      const name = $page.variables.projectName;

      function money(sym, n) {
        if (n === null || n === undefined) return '—';
        return sym + Number(n).toLocaleString('en-US');
      }

      // 1. Resolve the accrual by id (preferred) or fall back to project name.
      let header = null;
      try {
        if (accrualId != null) {
          const oneRes = await Actions.callRest(context, {
            endpoint: 'oc_accrual/getAccrualById',
            uriParams: { id: accrualId }
          });
          if (oneRes.ok) header = (oneRes.body.items || [])[0];
        } else {
          const listRes = await Actions.callRest(context, { endpoint: 'oc_accrual/getAccruals' });
          if (listRes.ok) {
            header = (listRes.body.items || []).find(function (r) { return r.project_name === name; });
          }
        }
      } catch (e) { /* handled below */ }

      if (!header) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Not found',
          message: 'No accrual found' + (name ? ' for ' + name : '') + '.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      const sym = SYM[header.currency_code] || '';
      const mm = ('0' + header.period_month).slice(-2);

      $page.variables.ad_accrualId = header.accrual_id;
      $page.variables.ad_accrualNumber = header.accrual_number || '';
      $page.variables.ad_projPk = header.project_id;
      $page.variables.ad_projName = header.project_name || name || '';
      $page.variables.ad_projNum = header.project_number;
      $page.variables.ad_contract = header.contract_number || '';
      $page.variables.ad_opp = header.opportunity_name || '';
      $page.variables.ad_client = header.customer_name || '';
      $page.variables.ad_currency = header.currency_code || '';
      $page.variables.ad_status = header.status || 'Draft';
      $page.variables.ad_month = header.period_year + '-' + mm;
      $page.variables.ad_periodYear = header.period_year;
      $page.variables.ad_periodMonth = header.period_month;
      $page.variables.ad_model = header.revenue_model || '';
      $page.variables.ad_modelKey = modelKeyOf(header.revenue_model);
      $page.variables.ad_calcRev = money(sym, header.total_calc_revenue);
      $page.variables.ad_milestoneRev = money(sym, header.total_milestone_revenue);
      $page.variables.ad_pageTitle = 'Accrual Detail — ' +
        (header.accrual_number ? header.accrual_number + ' · ' : '') + ($page.variables.ad_projName);

      // 2. Per-resource lines -> all four model grids.
      let lines = [];
      try {
        const linesRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualLines',
          uriParams: { id: header.accrual_id }
        });
        if (linesRes.ok) lines = linesRes.body.items || [];
      } catch (e) { lines = []; }

      $page.variables.ad_resources = lines.length;

      const tmRows = lines.map(function (r) {
        return {
          emp_id: r.employee_id, emp: r.employee_name, cap_type: r.cap_type, cap_hrs: r.cap_hours,
          total_ts: r.total_ts_hours, billable: r.billable_hours, nonbill: r.non_billable_hours,
          role: r.client_role, country: r.country,
          rate_disp: money(sym, r.bill_rate_per_hr), calc_rev: money(sym, r.calculated_revenue)
        };
      });
      $page.variables.tmRowsADP.data = tmRows;
      // Plain array kept for the structured PDF export (adExportPdfChain).
      $page.variables.ad_lines = tmRows;

      const capRows = lines.map(function (r) {
        return {
          emp_id: r.employee_id, emp: r.employee_name, cap_type: r.cap_type, cap_hrs: r.cap_hours,
          total_ts: r.total_ts_hours, billable: r.billable_hours, role: r.client_role, rate: r.bill_rate_per_hr
        };
      });
      $page.variables.capRows = capRows;
      $page.variables.capRowsADP.data = capRows;

      $page.variables.msRowsADP.data = lines.map(function (r) {
        return {
          emp_id: r.employee_id, emp: r.employee_name, cap_type: r.cap_type, cap_hrs: r.cap_hours,
          total_ts: r.total_ts_hours, billable: r.billable_hours, nonbill: r.non_billable_hours,
          role: r.client_role, rate_disp: money(sym, r.bill_rate_per_hr), pq_rev: money(sym, r.pq_revenue)
        };
      });

      $page.variables.volRowsADP.data = lines.map(function (r) {
        return {
          emp_id: r.employee_id, emp: r.employee_name, total_ts: r.total_ts_hours, billable: r.billable_hours,
          role: r.client_role, tier: r.volume_tier, eff_rate: money(sym, r.effective_rate),
          vol_rev: money(sym, r.volume_revenue)
        };
      });

      // 3. Milestone snapshot (Milestone / Capacity models).
      try {
        const msRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualMilestones',
          uriParams: { id: header.accrual_id }
        });
        if (msRes.ok) {
          $page.variables.msMilestonesADP.data = (msRes.body.items || []).map(function (m) {
            return {
              name: m.milestone_name, due: m.due_date, amount: money(sym, m.amount),
              billed: m.is_billed === 'Y' ? 'Yes' : 'No'
            };
          });
        }
      } catch (e) { /* leave empty */ }

      // 4. Balance to Go (Milestone model).
      try {
        const btgRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualBtg',
          uriParams: { id: header.accrual_id }
        });
        if (btgRes.ok && (btgRes.body.items || []).length) {
          const b = btgRes.body.items[0];
          $page.variables.ad_btgTotal = b.total_effort_hrs;
          $page.variables.ad_btgToGo = b.effort_to_go_hrs;
          $page.variables.msPmConfirm = b.pm_confirmation_note || '';
        }
      } catch (e) { /* leave defaults */ }

      // 5. Version history (Confirm / Reopen audit).
      try {
        const verRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualVersions',
          uriParams: { id: header.accrual_id }
        });
        if (verRes.ok) {
          const vers = (verRes.body.items || []).map(function (v) {
            return {
              version_id: v.version_id,
              version_no: v.version_no,
              action: v.action,
              status: v.status,
              revenue_disp: money(sym, v.total_calc_revenue),
              resources: v.total_resources,
              action_by: v.action_by,
              action_on_disp: (v.action_on || '').replace('T', ' ').substring(0, 16)
            };
          });
          $page.variables.accrualVersionsADP.data = vers;
          $page.variables.ad_versions = vers;
          $page.variables.ad_hasVersions = vers.length > 0;
        } else {
          $page.variables.accrualVersionsADP.data = [];
          $page.variables.ad_versions = [];
          $page.variables.ad_hasVersions = false;
        }
      } catch (e) {
        $page.variables.accrualVersionsADP.data = [];
        $page.variables.ad_versions = [];
        $page.variables.ad_hasVersions = false;
      }

      await Actions.callChain(context, { chain: 'capRecalcChain' });
    }
  }

  return adLoadChain;
});
