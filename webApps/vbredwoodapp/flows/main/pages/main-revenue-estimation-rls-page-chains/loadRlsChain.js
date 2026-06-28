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

        /* Store full RC labour line data (with country_id, dates) for client-side
           filtering in filterClientRolesByCountryChain when country/dates change. */
        var rcRoles = (rcRolesJson && rcRolesJson.items) || [];
        $page.variables.rcRolesRaw = rcRoles;

        /* Initial clientRoleOptions: all RC roles (no country filter yet).
           Falls back to all corp roles when the RC has no labour lines yet. */
        var roleSource = rcRoles.length > 0
          ? rcRoles
          : (rolesResp.ok ? ((rolesResp.body && rolesResp.body.items) || []) : []);
        var roleOpts = roleSource.map(function(r) {
          return { value: r.role_id, label: r.role_name + (r.grade ? ' (' + r.grade + ')' : '') };
        });
        roleOpts.sort(function(a, b) { return a.label.localeCompare(b.label); });
        $page.variables.clientRoleOptions.data = roleOpts;

        /* Map from role_catalogue_id → RC role info, used to display
           client_role_name using the RC label (not the corp master label). */
        var rcRoleMap = {};
        rcRoles.forEach(function(r) { rcRoleMap[r.role_id] = r; });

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

        /* Enrich with grade (from staffed role) and client_role_name (from client role id) */
        var rlsModel = $page.variables.revenueModel || '';
        var rlsCurrency = $page.variables.currencyCode || '';
        var today = new Date().toISOString().slice(0, 10);
        var liveRates = $page.variables.corpRateMasterRaw || [];
        items = items.map(function(item) {
          var staffedRole = roleMap[item.role_id];
          if (staffedRole && !item.grade) {
            item.grade = staffedRole.grade || '';
          }
          if (!item.client_role_name) {
            /* Prefer RC role label (exact name from the rate card) over corp master */
            var rcRole     = rcRoleMap[item.client_role_id];
            var clientRole = rcRole || roleMap[item.client_role_id];
            item.client_role_name = clientRole
              ? clientRole.role_name + (clientRole.grade ? ' (' + clientRole.grade + ')' : '')
              : (item.client_role_id ? String(item.client_role_id) : '');
          }
          /* Live corp rate: override stored values with current Corp Rate Master rates
             so the display and KPI match what compute_pnl uses. Captures both
             cost_per_hr (display column) and cost_per_month (KPI calculation).
             Contractors use contractor_cost_per_hr instead and are left unchanged. */
          if (item.resource_type !== 'Contractor') {
            /* Match Corp Rate Master using the same criteria as compute_pnl:
               role_id + country_id + currency_code + Active status + effective date.
               Prevents picking the wrong row when a role has multiple currency
               entries or overlapping date ranges. */
            var liveMatch = null;
            for (var lri = 0; lri < liveRates.length; lri++) {
              var lr = liveRates[lri];
              if (lr.role_id != item.role_id)       continue;
              if (lr.country_id != item.country_id)  continue;
              if (rlsCurrency && lr.currency_code !== rlsCurrency) continue;
              var lrStart = lr.effective_start_date || '0000-01-01';
              var lrEnd   = lr.effective_end_date   || '9999-12-31';
              if (today >= lrStart && today <= lrEnd) { liveMatch = lr; break; }
            }
            if (liveMatch) {
              if (liveMatch.cost_per_hr    != null) item.corp_rate_per_hr    = Math.round(liveMatch.cost_per_hr    * 100) / 100;
              if (liveMatch.cost_per_month != null) item.live_cost_per_month = Math.round(liveMatch.cost_per_month * 100) / 100;
            }
          }
          /* Round rate columns to 2 dp for display in the grid */
          if (item.corp_rate_per_hr        != null) item.corp_rate_per_hr        = Math.round(item.corp_rate_per_hr        * 100) / 100;
          if (item.bill_rate_per_hr        != null) item.bill_rate_per_hr        = Math.round(item.bill_rate_per_hr        * 100) / 100;
          if (item.contractor_cost_per_hr  != null) item.contractor_cost_per_hr  = Math.round(item.contractor_cost_per_hr  * 100) / 100;
          return item;
        });

        $page.variables.rlsADP.data = items;

        /* Smart-search filter options — distinct values pulled straight from the loaded
           rows so each filter's selected value matches the row field exactly. */
        (function buildRlsFilterOptions() {
          function distinct(field) {
            var seen = {}, out = [];
            items.forEach(function(it) {
              var v = it[field];
              if (v == null || v === '') { return; }
              v = String(v);
              if (!seen[v]) { seen[v] = true; out.push({ value: v, label: v }); }
            });
            out.sort(function(a, b) { return a.label.localeCompare(b.label); });
            return out;
          }
          $page.variables.roleNameFilterADP.data   = distinct('role_name');
          $page.variables.gradeFilterADP.data      = distinct('grade');
          $page.variables.clientRoleFilterADP.data = distinct('client_role_name');
          $page.variables.countryFilterADP.data    = distinct('country_name');
          $page.variables.cityFilterADP.data       = distinct('city');

          /* Client Interview is stored as Y/N — keep the value but show friendly labels. */
          var ciSeen = {}, ci = [];
          items.forEach(function(it) {
            var v = it.client_interview;
            if (v == null || v === '') { return; }
            v = String(v);
            if (!ciSeen[v]) {
              ciSeen[v] = true;
              ci.push({ value: v, label: v === 'Y' ? 'Yes' : v === 'N' ? 'No' : v });
            }
          });
          $page.variables.clientInterviewFilterADP.data = ci;
        })();

        /* KPI totals computed directly from loaded RLS lines so they update
           immediately on every add/edit/delete without waiting for compute_pnl.
           Financial Summary uses oc_est_pnl_monthly as the authoritative source. */
        var totalCost = 0, totalRevenue = 0;
        items.forEach(function(item) {
          var start  = item.eff_start_date ? new Date(item.eff_start_date) : null;
          var end    = item.eff_end_date   ? new Date(item.eff_end_date)   : null;
          var months = (start && end)
            ? Math.max(1, (end.getFullYear() - start.getFullYear()) * 12 + (end.getMonth() - start.getMonth()) + 1)
            : 1;
          var hrsPerMonth = (item.billable_hrs_per_day || 8) * 21;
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

        var monthlyMap = {};
        items.forEach(function(item) {
          var label  = item.role_name || ('Line ' + item.line_no);
          var iStart = item.eff_start_date ? new Date(item.eff_start_date) : null;
          var iEnd   = item.eff_end_date   ? new Date(item.eff_end_date)   : null;
          var rc     = item.resource_count  || 1;
          var alloc  = (item.allocation_pct || 100) / 100;
          if (!monthlyMap[label]) { monthlyMap[label] = { row_label: label }; }
          var row = monthlyMap[label];
          monthCols.forEach(function(m) {
            if (!iStart || !iEnd) { return; }
            var mS = new Date(m.year, m.month - 1, 1);
            var mE = new Date(m.year, m.month, 0);
            if (iEnd < mS || iStart > mE) { return; }
            var oS   = iStart > mS ? iStart : mS;
            var oE   = iEnd   < mE ? iEnd   : mE;
            var days = Math.round((oE - oS) / 86400000) + 1;
            var hc   = Math.round((days / mE.getDate()) * rc * alloc * 100) / 100;
            row[m.field] = Math.round(((Number(row[m.field]) || 0) + hc) * 100) / 100;
          });
        });
        var monthly = Object.keys(monthlyMap).map(function(k) {
          var row = monthlyMap[k];
          monthCols.forEach(function(m) {
            row[m.field] = row[m.field] > 0 ? String(row[m.field]) : '';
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
