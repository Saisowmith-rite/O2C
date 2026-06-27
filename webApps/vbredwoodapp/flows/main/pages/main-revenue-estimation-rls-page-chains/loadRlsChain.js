/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';

        var [response, rolesResp, rcRolesJson, ratesResp] = await Promise.all([
          Actions.callRest(context, { endpoint: 'oc_estimation/getRlsLines', uriParams: { id: estimationId } }),
          Actions.callRest(context, { endpoint: 'oc_estimation/getCorpRoles' }),
          fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/rc-client-roles',
            { credentials: 'include', headers: { 'Accept': 'application/json' } })
            .then(function(r) { return r.ok ? r.json() : null; })
            .catch(function() { return null; }),
          Actions.callRest(context, { endpoint: 'oc_corp_master/listCorpRates' })
        ]);

        var roleMap = {};
        if (rolesResp.ok) {
          var rawRoles = (rolesResp.body && rolesResp.body.items) || [];
          $page.variables.masterCorpRolesRaw = rawRoles;
          rawRoles.forEach(function(r) { roleMap[r.role_id] = r; });
        }

        /* Build clientRoleOptions from RC labour lines (filtered to this estimation's
           rate card) so the dropdown only shows roles actually on the rate card.
           Falls back to all corp roles when the RC has no labour lines yet. */
        var rcRoles = (rcRolesJson && rcRolesJson.items) || [];
        var roleSource = rcRoles.length > 0 ? rcRoles : (rolesResp.ok ? ((rolesResp.body && rolesResp.body.items) || []) : []);
        var roleOpts = roleSource.map(function(r) {
          return { value: r.role_id, label: r.role_name + (r.grade ? ' (' + r.grade + ')' : '') };
        });
        roleOpts.sort(function(a, b) { return a.label.localeCompare(b.label); });
        $page.variables.clientRoleOptions.data = roleOpts;

        /* Role Name dropdown sourced from the Corporate Rate Master
         * (oc_corp_master/listCorpRates) — distinct role_name values.
         * Grade options are derived per selected role — see buildGradeOptionsForRoleChain. */
        if (ratesResp.ok) {
          var rateRows = (ratesResp.body && ratesResp.body.items) || [];
          $page.variables.corpRateMasterRaw = rateRows;
          var rateRoleSet = {};
          rateRows.forEach(function(r) {
            if (r.role_name) rateRoleSet[r.role_name] = true;
          });
          $page.variables.roleNameOptions.data = Object.keys(rateRoleSet).sort()
            .map(function(n) { return { value: n, label: n }; });
        }

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var body   = response.body || {};
        var items  = Array.isArray(body.items) ? body.items : (Array.isArray(body) ? body : []);

        /* Auto-seed RLS from rate card for T&M estimations when no lines exist yet */
        if (items.length === 0 && $page.variables.revenueModel === 'Labor / T&M') {
          try {
            var seedResp = await fetch(
              'https://ords-sit.rite.digital/ords/o2c_uat/oc/estimations/' + estimationId + '/rls/seed-from-rc',
              { method: 'POST', credentials: 'include', headers: { 'Content-Type': 'application/json' }, body: '{}' }
            );
            if (seedResp.ok) {
              var reloadResp = await Actions.callRest(context, { endpoint: 'oc_estimation/getRlsLines', uriParams: { id: estimationId } });
              if (reloadResp.ok) {
                var reloadBody = reloadResp.body || {};
                items = Array.isArray(reloadBody.items) ? reloadBody.items : (Array.isArray(reloadBody) ? reloadBody : []);
              }
            }
          } catch (seedErr) {
            console.warn('[loadRlsChain] T&M auto-seed failed:', seedErr && seedErr.message);
          }
        }

        /* Enrich with grade (from staffed role) and client_role_name (from client role id) */
        var rlsModel = $page.variables.revenueModel || '';
        items = items.map(function(item) {
          var staffedRole = roleMap[item.role_id];
          if (staffedRole && !item.grade) {
            item.grade = staffedRole.grade || '';
          }
          if (!item.client_role_name) {
            var clientRole = roleMap[item.client_role_id];
            item.client_role_name = clientRole
              ? clientRole.role_name + (clientRole.grade ? ' (' + clientRole.grade + ')' : '')
              : '';
          }
          /* bill_rate_per_hr is shown for all models — updated by the
             RC labour line discount flow and visible here for reference. */
          return item;
        });

        $page.variables.rlsADP.data = items;

        /* KPI totals: fetch from oc_est_pnl_monthly (source of truth).
         * Fall back to RLS line estimates only when the pnl table is empty. */
        var kpiSet = false;
        try {
          var pnlFetch = await fetch(
            'https://ords-sit.rite.digital/ords/o2c_uat/oc/estimations/' + estimationId + '/pnl',
            { credentials: 'include', headers: { 'Accept': 'application/json' } }
          );
          if (pnlFetch.ok) {
            var pnlJson = await pnlFetch.json();
            var pnlRows = Array.isArray(pnlJson.items) ? pnlJson.items : [];
            if (pnlRows.length > 0) {
              var sumGRev = pnlRows.reduce(function(s, r) { return s + (Number(r.gross_revenue) || 0); }, 0);
              var sumTCost = pnlRows.reduce(function(s, r) { return s + (Number(r.total_cost)    || 0); }, 0);
              var sumGM   = pnlRows.reduce(function(s, r) { return s + (Number(r.gross_margin)  || 0); }, 0);
              $page.variables.totalCost      = Math.round(sumTCost * 100) / 100;
              $page.variables.grossRevenue   = Math.round(sumGRev  * 100) / 100;
              $page.variables.grossMarginPct = sumGRev !== 0 ? Math.round((sumGM / sumGRev) * 10000) / 100 : 0;
              kpiSet = true;
            }
          }
        } catch (pnlErr) {
          console.warn('[loadRlsChain] pnl fetch failed:', pnlErr && pnlErr.message);
        }

        /* RLS fallback — only when pnl table has no rows yet */
        if (!kpiSet) {
          var totalCost = 0, totalRevenue = 0;
          items.forEach(function(item) {
            var start  = item.eff_start_date ? new Date(item.eff_start_date) : null;
            var end    = item.eff_end_date   ? new Date(item.eff_end_date)   : null;
            var months = (start && end)
              ? Math.max(1, (end.getFullYear() - start.getFullYear()) * 12 + (end.getMonth() - start.getMonth()))
              : 1;
            var hrsPerMonth = (item.billable_hrs_per_day || 8) * 22;
            var allocFactor = (item.allocation_pct  || 100) / 100;
            var utilFactor  = (item.utilization_pct || 100) / 100;
            var count       = item.resource_count || 1;
            totalCost    += (item.corp_rate_per_hr || 0) * count * hrsPerMonth * allocFactor * months;
            totalRevenue += (item.bill_rate_per_hr || 0) * count * hrsPerMonth * utilFactor  * months;
          });
          var grossMarginPct = totalRevenue > 0 ? ((totalRevenue - totalCost) / totalRevenue * 100) : 0;
          $page.variables.totalCost      = Math.round(totalCost    * 100) / 100;
          $page.variables.grossRevenue   = Math.round(totalRevenue * 100) / 100;
          $page.variables.grossMarginPct = Math.round(grossMarginPct * 100) / 100;
        }

        /* Build monthly summary from loaded items (computed on frontend) */
        var monthNames = ['', 'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

        var minStart = null, maxEnd = null;
        items.forEach(function(item) {
          if (item.eff_start_date) {
            var d = new Date(item.eff_start_date);
            if (!minStart || d < minStart) minStart = d;
          }
          if (item.eff_end_date) {
            var d2 = new Date(item.eff_end_date);
            if (!maxEnd || d2 > maxEnd) maxEnd = d2;
          }
        });

        var monthCols = [];
        if (minStart && maxEnd && minStart <= maxEnd) {
          var cy = minStart.getFullYear(), cm = minStart.getMonth() + 1;
          var ey = maxEnd.getFullYear(),   em = maxEnd.getMonth()   + 1;
          while (cy < ey || (cy === ey && cm <= em)) {
            var lbl = monthNames[cm] + ' ' + String(cy).slice(2);
            monthCols.push({ label: lbl, field: lbl.toLowerCase().replace(' ', '_'), year: cy, month: cm });
            cm++; if (cm > 12) { cm = 1; cy++; }
          }
        }

        var monthly = items.map(function(item) {
          var row = { row_label: item.role_name || ('Line ' + item.line_no) };
          var iStart = item.eff_start_date ? new Date(item.eff_start_date) : null;
          var iEnd   = item.eff_end_date   ? new Date(item.eff_end_date)   : null;
          var rc     = item.resource_count  || 1;
          var alloc  = (item.allocation_pct || 100) / 100;
          monthCols.forEach(function(m) {
            if (!iStart || !iEnd) { row[m.field] = ''; return; }
            var mS = new Date(m.year, m.month - 1, 1);
            var mE = new Date(m.year, m.month, 0);
            if (iEnd < mS || iStart > mE) { row[m.field] = ''; return; }
            var oS   = iStart > mS ? iStart : mS;
            var oE   = iEnd   < mE ? iEnd   : mE;
            var days = Math.round((oE - oS) / 86400000) + 1;
            var hc   = Math.round((days / mE.getDate()) * rc * alloc * 100) / 100;
            row[m.field] = hc > 0 ? String(hc) : '';
          });
          return row;
        });

        var cols = [{ headerText: 'Role', field: 'row_label', width: '200px', frozenEdge: 'start' }];
        monthCols.forEach(function(m) {
          cols.push({ headerText: m.label, field: m.field, width: '90px' });
        });
        $page.variables.monthlySummaryColumns = cols;
        $page.variables.monthlySummaryADP.data = monthly;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: err.message || 'Failed to load Resource Loading Sheet.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadRlsChain;
});
