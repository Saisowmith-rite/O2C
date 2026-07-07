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

        var [response, rolesResp, rcRolesJson, ratesResp, cfResp] = await Promise.all([
          /* Read RLS lines via a cache-busted direct fetch. Actions.callRest goes through VB
             offline-persistence, which returns a STALE 304 right after a save — so the reloaded
             table + monthly summary would show the pre-edit numbers ("reload shows old value").
             A unique ?nocache= forces a fresh read (same pattern as fetchCustomersChain). */
          fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/rls?nocache=' + Date.now(),
            { credentials: 'include', headers: { 'Accept': 'application/json' } })
            .then(function (r) { return r.json().then(
              function (j) { return { ok: r.ok, status: r.status, body: j }; },
              function ()  { return { ok: r.ok, status: r.status, body: null }; }); })
            .catch(function (e) { return { ok: false, status: 0, body: { error: (e && e.message) || 'network error' } }; }),
          Actions.callRest(context, { endpoint: 'oc_estimation/getCorpRoles' }),
          fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/rc-client-roles',
            { credentials: 'include', headers: { 'Accept': 'application/json' } })
            .then(function(r) { return r.ok ? r.json() : null; })
            .catch(function() { return null; }),
          Actions.callRest(context, { endpoint: 'oc_corp_master/listCorpRates' }),
          /* Conversion rates for Corp Rate Master → Rate Card currency conversion in
             the Add Resource modal — same table the Conversion Factor admin page uses. */
          Actions.callRest(context, { endpoint: 'oc_masters/getConversionFactors' })
        ]);

        $page.variables.conversionFactorsRaw = (cfResp.ok && cfResp.body && cfResp.body.items) || [];

        var roleMap = {};
        if (rolesResp.ok) {
          var rawRoles = (rolesResp.body && rolesResp.body.items) || [];
          $page.variables.masterCorpRolesRaw = rawRoles;
          rawRoles.forEach(function(r) { roleMap[r.role_id] = r; });
        }

        /* Build clientRoleOptions from RC labour lines (filtered to this estimation's
           rate card) so the dropdown only shows roles actually on the rate card.
           Falls back to all corp roles when the RC has no labour lines yet.
           The raw rows (incl. country + effective dates per labour line) are kept in
           rcClientRolesRaw so buildClientRoleOptionsChain can re-filter the dropdown by
           the selected Country and effective date window. */
        var rcRoles = (rcRolesJson && rcRolesJson.items) || [];
        var roleSource = rcRoles.length > 0
          ? rcRoles
          : (rolesResp.ok ? ((rolesResp.body && rolesResp.body.items) || []) : []);
        $page.variables.rcClientRolesRaw = roleSource;

        /* Base (unfiltered) option list — deduped by role id + label. */
        var seenRole = {}, roleOpts = [];
        roleSource.forEach(function(r) {
          var label = r.role_name + (r.grade ? ' (' + r.grade + ')' : '');
          var key   = r.role_id + '|' + label;
          if (!seenRole[key]) { seenRole[key] = true; roleOpts.push({ value: r.role_id, label: label }); }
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
            /* Fallback: match by role_name when role_id was saved from oc_role_catalogue
               (wrong ID space) and the primary match found nothing. */
            if (!liveMatch && item.role_name) {
              for (var lri2 = 0; lri2 < liveRates.length; lri2++) {
                var lr2 = liveRates[lri2];
                if (!lr2.role_name || lr2.role_name !== item.role_name) continue;
                if (lr2.country_id != item.country_id)                  continue;
                if (rlsCurrency && lr2.currency_code !== rlsCurrency)    continue;
                var lr2Start = lr2.effective_start_date || '0000-01-01';
                var lr2End   = lr2.effective_end_date   || '9999-12-31';
                if (today >= lr2Start && today <= lr2End) { liveMatch = lr2; break; }
              }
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

        /* Stored monthly-headcount OVERRIDES per line (is_override='Y') so the Monthly
           Headcount summary reflects manual edits, not just resource_count × alloc%. */
        var ovrByLine = {};
        try {
          var ovrResults = await Promise.all(items.map(function (it) {
            if (it.line_id == null) return Promise.resolve(null);
            /* Cache-busted fetch (see the getRlsLines note above): offline-persistence would
               otherwise serve a stale override map, so the summary would ignore just-saved edits. */
            return fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/rls/' + it.line_id + '/monthly?nocache=' + Date.now(),
                { credentials: 'include', headers: { 'Accept': 'application/json' } })
              .then(function (r) { return r.ok
                ? r.json().then(function (j) { return { lineId: it.line_id, resp: { ok: true, body: j } }; })
                : { lineId: it.line_id, resp: { ok: false } }; })
              .catch(function () { return null; });
          }));
          ovrResults.forEach(function (o) {
            if (o && o.resp && o.resp.ok) {
              var map = {};
              ((o.resp.body && o.resp.body.items) || []).forEach(function (row) {
                if (String(row.is_override) === 'Y') {
                  map[Number(row.period_year) + '-' + Number(row.period_month)] = Number(row.headcount) || 0;
                }
              });
              ovrByLine[o.lineId] = map;
            }
          });
        } catch (e) { /* summary falls back to computed HC */ }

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
        })();

        /* KPI totals — use the AUTHORITATIVE P&L (oc_est_pnl_monthly) so the
           Total Cost / Gross Revenue / Gross Margin cards match the Estimation
           Detail and every other screen (which all read the P&L). The local
           per-line estimate is kept only as a fallback for when the P&L hasn't
           been computed yet (so the cards still show something immediately). */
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
        var kCost = Math.round(totalCost    * 100) / 100;
        var kRev  = Math.round(totalRevenue * 100) / 100;
        var kPct  = totalRevenue > 0 ? Math.round(((totalRevenue - totalCost) / totalRevenue * 100) * 100) / 100 : 0;

        try {
          /* Cache-busted like the RLS + monthly fetches above. Without ?nocache= the
             browser served a stale P&L right after a save, so the KPI cards (Total Cost /
             Gross Revenue / Gross Margin) kept the pre-edit numbers and only refreshed
             after navigating away and back. compute_pnl has already run by now (saveRls
             awaits saveEstimation before calling this chain), so a fresh read is correct. */
          var pnlFetch = await fetch(
            ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl?nocache=' + Date.now(),
            { credentials: 'include', headers: { 'Accept': 'application/json' } }
          );
          if (pnlFetch.ok) {
            var pnlJson = await pnlFetch.json();
            var pnlRows = Array.isArray(pnlJson.items) ? pnlJson.items : [];
            if (pnlRows.length > 0) {
              kRev  = Math.round(pnlRows.reduce(function(s, r) { return s + (Number(r.gross_revenue) || 0); }, 0) * 100) / 100;
              kCost = Math.round(pnlRows.reduce(function(s, r) { return s + (Number(r.total_cost)    || 0); }, 0) * 100) / 100;
              var kGm = Math.round(pnlRows.reduce(function(s, r) { return s + (Number(r.gross_margin)  || 0); }, 0) * 100) / 100;
              kPct  = kRev !== 0 ? Math.round((kGm / kRev) * 10000) / 100 : 0;
            }
          }
        } catch (pnlErr) { /* keep the local estimate as fallback */ }

        $page.variables.totalCost      = kCost;
        $page.variables.grossRevenue   = kRev;
        $page.variables.grossMarginPct = kPct;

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
            /* Manual monthly-headcount override wins over the computed value. */
            var lineOvr = ovrByLine[item.line_id];
            if (lineOvr && Object.prototype.hasOwnProperty.call(lineOvr, m.year + '-' + m.month)) {
              hc = Number(lineOvr[m.year + '-' + m.month]) || 0;
            }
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
          cols.push({ headerText: m.label, field: m.field, width: '90px', year: m.year });
        });
        $page.variables.monthlySummaryColumns = cols;
        $page.variables.monthlySummaryADP.data = monthly;

        /* Year filter dropdown for the summary table — lets the user narrow the
           (potentially many-month, multi-year) column list down to one year at a time
           instead of scrolling through every month. */
        var summaryYears = [], seenSummaryYears = {};
        monthCols.forEach(function(m) {
          if (!seenSummaryYears[m.year]) { seenSummaryYears[m.year] = true; summaryYears.push(m.year); }
        });
        summaryYears.sort();
        var summaryYearOpts = [{ value: 'all', label: 'All Years' }];
        summaryYears.forEach(function(y) { summaryYearOpts.push({ value: String(y), label: String(y) }); });
        $page.variables.monthlySummaryYearOptions.data = summaryYearOpts;
        if (summaryYears.length > 0 &&
            $page.variables.monthlySummaryYearFilter !== 'all' &&
            summaryYears.indexOf(Number($page.variables.monthlySummaryYearFilter)) < 0) {
          $page.variables.monthlySummaryYearFilter = 'all';
        }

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
