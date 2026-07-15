/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions', 'vb/ArrayDataProvider2'],
       (ActionChain, Actions, ArrayDataProvider2) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

  class loadEstimationDetailChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var [response, rlsCountResp, ocrCountResp, oppsResp] = await Promise.all([
          Actions.callRest(context, { endpoint: 'oc_estimation/getEstimationById', uriParams: { id: estimationId } }),
          Actions.callRest(context, { endpoint: 'oc_estimation/getRlsLines',       uriParams: { id: estimationId } }),
          Actions.callRest(context, { endpoint: 'oc_estimation/getOtherCosts',     uriParams: { id: estimationId } }),
          Actions.callRest(context, { endpoint: 'oc_masters/listOpportunities' })
        ]);

        // 304 = Not Modified — VB offline-persistence can expose this raw;
        // treat it as success so the cached body is still processed.
        if (!response.ok && response.status !== 304) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var rawBody = response.body || {};
        // ORDS source_type_plsql via HTP.P may deliver the body as a raw string
        // (text/html Content-Type) rather than a pre-parsed object.  Parse it so
        // all subsequent property accesses work correctly.
        if (typeof rawBody === 'string') {
          try { rawBody = JSON.parse(rawBody); } catch (e) { rawBody = {}; }
        }
        // ORDS may wrap in items[] or return a flat object
        var src = (Array.isArray(rawBody.items) && rawBody.items.length > 0)
          ? rawBody.items[0]
          : rawBody;

        // Normalise P&L totals (nested camelCase from ORDS HTP.P handler)
        var pnl   = src.pnlTotals || {};
        var grev  = (pnl.grossRevenue  != null) ? pnl.grossRevenue  : (src.gross_revenue || 0);
        var tcost = (pnl.totalCost     != null) ? pnl.totalCost     : (src.total_cost    || 0);
        var gm    = (pnl.grossMargin   != null) ? pnl.grossMargin
                    : ((src.gross_margin != null) ? src.gross_margin : (grev - tcost));
        var gmPct = (pnl.grossMarginPct != null) ? pnl.grossMarginPct
                    : ((src.gross_margin_pct != null) ? src.gross_margin_pct
                       : (grev > 0 ? (gm / grev * 100) : 0));

        /* Fetch actual P&L totals from oc_est_pnl_monthly via native fetch.
         * The backend getEstimationById handler only returns totalCost from the
         * estimation header (which is 0 until explicitly updated). Summing the
         * monthly rows gives the true computed totals. */
        var rlsBody  = (rlsCountResp && rlsCountResp.ok) ? (rlsCountResp.body || {}) : {};
        var rlsLines = Array.isArray(rlsBody.items) ? rlsBody.items
                     : (Array.isArray(rlsBody) ? rlsBody : []);

        /* Sync RC bill rates → stored oc_est_rls_line.bill_rate_per_hr before
         * compute_pnl runs, so PNL reflects the current Rate Card rates. */
        var rcIdForSync = src.rate_card_id || src.rateCardId || null;
        if (rcIdForSync && (src.status || '') === 'Draft') {
          try {
            await fetch(ORDS_BASE + '/oc/ratecards/' + rcIdForSync + '/sync-rls-bill-rates', {
              method: 'POST', credentials: 'include',
              headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
              body: JSON.stringify({ user: 'VBCS' })
            });
          } catch (syncErr) {
            console.warn('[detailChain] sync-rls-bill-rates non-fatal:', syncErr && syncErr.message);
          }
        }

        /* Recompute PNL on load for Draft estimations so KPIs are always current
         * (RC milestone changes, RLS edits, etc. are reflected without a manual save). */
        if ((src.status || '') === 'Draft') {
          try {
            await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
              method: 'POST', credentials: 'include',
              headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
              body: JSON.stringify({ actor: 'VBCS', comments: '' })
            });
          } catch (saveErr) {
            console.warn('[detailChain] auto-save non-fatal:', saveErr && saveErr.message);
          }
        }

        try {
          var pnlFetch = await fetch(
            ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl',
            { credentials: 'include', headers: { 'Accept': 'application/json' } }
          );
          if (pnlFetch.ok) {
            var pnlJson = await pnlFetch.json();
            var pnlRows = Array.isArray(pnlJson.items) ? pnlJson.items : [];
            if (pnlRows.length > 0) {
              grev  = Math.round(pnlRows.reduce(function(s, r) { return s + (Number(r.gross_revenue) || 0); }, 0) * 100) / 100;
              tcost = Math.round(pnlRows.reduce(function(s, r) { return s + (Number(r.total_cost)    || 0); }, 0) * 100) / 100;
              gm    = Math.round(pnlRows.reduce(function(s, r) { return s + (Number(r.gross_margin)  || 0); }, 0) * 100) / 100;
              gmPct = grev !== 0 ? Math.round((gm / grev) * 10000) / 100 : 0;
            }
          }
        } catch (pnlErr) {
          console.warn('[detailChain] pnl fetch failed (non-fatal):', pnlErr && pnlErr.message);
        }

        /* RLS fallback: if pnl table still empty and tcost is still 0, estimate from resource lines */
        if (tcost === 0 && rlsLines.length > 0) {
          var calcCost = 0, calcRev = 0;
          rlsLines.forEach(function(item) {
            var s = item.eff_start_date ? new Date(item.eff_start_date) : null;
            var e = item.eff_end_date   ? new Date(item.eff_end_date)   : null;
            var months = (s && e)
              ? Math.max(1, (e.getFullYear() - s.getFullYear()) * 12 + (e.getMonth() - s.getMonth()) + 1)
              : 1;
            var hrsPerMonth = (item.billable_hrs_per_day || 8) * 21;
            var allocFactor = (item.allocation_pct  || 100) / 100;
            var utilFactor  = (item.utilization_pct || 100) / 100;
            var count       = item.resource_count || 1;
            calcCost += (item.corp_rate_per_hr || 0) * count * hrsPerMonth * allocFactor * months;
            calcRev  += (item.bill_rate_per_hr || 0) * count * hrsPerMonth * utilFactor  * months;
          });
          tcost = Math.round(calcCost * 100) / 100;
          if (grev === 0) grev = Math.round(calcRev * 100) / 100;
          gm    = grev - tcost;
          gmPct = grev > 0 ? Math.round((gm / grev) * 10000) / 100 : 0;
        }

        // Duration in months
        var sd = src.startDate || src.start_date || '';
        var ed = src.endDate   || src.end_date   || '';
        var durMonths = src.durationMonths || src.duration_months || null;
        if (!durMonths && sd && ed) {
          // Inclusive month count — must match the New Estimation dialog's
          // calculateDurationChain (e.g. 01-Apr → 31-Jul = 4 months, not 3).
          var sp = String(sd).substring(0, 10).split('-');
          var ep = String(ed).substring(0, 10).split('-');
          var sy = parseInt(sp[0], 10), sm = parseInt(sp[1], 10);
          var ey = parseInt(ep[0], 10), em = parseInt(ep[1], 10);
          durMonths = (ey - sy) * 12 + (em - sm) + 1;
          if (durMonths < 0) durMonths = 0;
        }

        // ── FLAT PRIMITIVE VARIABLES (set FIRST — direct KO observables, always
        //    reactive regardless of typed-variable behaviour or VB Studio version) ──
        $page.variables.estRateCardId        = src.rateCardId        || src.rate_card_id       || null;
        $page.variables.estRateCardNumber    = src.rateCardNumber    || src.rate_card_number   || '';

        /* Auto-link: if no RC is linked yet, find an exact match (client + opportunity +
           revenue model) and write the FK back to the estimation silently.
           Runs only once — after the link is saved, subsequent loads find rate_card_id. */
        if (!$page.variables.estRateCardId) {
          try {
            var autoModel  = src.model || src.revenue_model || '';
            var autoClient = src.clientName || src.client_name || '';
            var autoOpp    = (src.opportunityName || src.opportunity_name || '').toLowerCase();
            var autoClientL = autoClient.toLowerCase();
            var rcListResp = await Actions.callRest(context, {
              endpoint: 'oc_ratecard/listRateCards'
            });
            if (rcListResp && rcListResp.ok) {
              var rcListBody = rcListResp.body || {};
              if (typeof rcListBody === 'string') { try { rcListBody = JSON.parse(rcListBody); } catch(e) { rcListBody = {}; } }
              var allRc = Array.isArray(rcListBody.items) ? rcListBody.items
                        : (Array.isArray(rcListBody) ? rcListBody : []);
              // Exact match: same client + opportunity + revenue model
              var matched = allRc.filter(function(rc) {
                return (rc.revenue_model || '') === autoModel &&
                       (rc.client_name || '').toLowerCase() === autoClientL &&
                       (rc.opportunity_name || '').toLowerCase() === autoOpp;
              });
              // Prefer highest rate_card_id (most recent) when multiple match
              matched.sort(function(a, b) { return (b.rate_card_id || 0) - (a.rate_card_id || 0); });
              var bestRc = matched[0] || null;
              if (bestRc && bestRc.rate_card_id) {
                try {
                  await Actions.callRest(context, {
                    endpoint:  'oc_estimation/updateEstimation',
                    uriParams: { id: estimationId },
                    body:      { rateCardId: bestRc.rate_card_id }
                  });
                  $page.variables.estRateCardId     = bestRc.rate_card_id;
                  $page.variables.estRateCardNumber = bestRc.rate_card_number || String(bestRc.rate_card_id);
                } catch (linkErr) {
                  console.warn('[detailChain] auto-link write non-fatal:', linkErr && linkErr.message);
                }
              }
            }
          } catch (autoLinkErr) {
            console.warn('[detailChain] auto-link lookup non-fatal:', autoLinkErr && autoLinkErr.message);
          }
        }

        // Rate-card gate: an estimation may proceed (section cards enabled) only once
        // its client+opportunity is tagged to a rate card. estRateCardId is set above
        // either from the estimation FK or by the auto-link block just run.
        $page.variables.estRateCardLinked = !!$page.variables.estRateCardId;

        $page.variables.estEstimationNumber = src.estimationNumber  || src.estimation_number  || '';
        $page.variables.estClientName        = src.clientName        || src.client_name        || '';
        $page.variables.estOpportunityName   = src.opportunityName   || src.opportunity_name   || '';
        $page.variables.estRevenueModel      = src.model             || src.revenue_model      || '';
        $page.variables.estCurrencyCode      = src.currencyCode      || src.currency_code      || '';
        $page.variables.estContractNumber    = src.contractNumber    || src.contract_number    || '';
        $page.variables.estProjectNumber     = src.projectNumber     || src.project_number     || src.projectId || src.project_id || '';
        $page.variables.estStartDate         = sd;
        $page.variables.estEndDate           = ed;
        $page.variables.estTransitionEndDate = src.transitionEndDate || src.transition_end_date || src.transition_end || '';
        $page.variables.estDurationMonths    = durMonths || 0;
        $page.variables.estStatus            = src.status            || '';
        // Superseded (non-latest) versions are read-only: a newer copy exists.
        $page.variables.estIsLatest          = (String(src.isLatest || src.is_latest || 'Y').toUpperCase() !== 'N');
        $page.variables.estTotalCost         = tcost;
        $page.variables.estGrossRevenue      = grev;
        $page.variables.estGrossMarginPct    = gmPct;

        // Opportunity date range — bounds the editable project dates (input min/max)
        // and backs the Save/Submit validation that estimation dates stay within the
        // opportunity period. opportunity_name is globally unique, so match by name.
        // Sourced from oc_masters/listOpportunities — the master feed carries the
        // opportunity's own start/end dates (the oc_lov LOV does not on this
        // instance). Absent/older opportunities simply leave the range blank.
        try {
          var oppsBody = (oppsResp && oppsResp.ok) ? (oppsResp.body || {}) : {};
          if (typeof oppsBody === 'string') { try { oppsBody = JSON.parse(oppsBody); } catch (e) { oppsBody = {}; } }
          var oppRows = Array.isArray(oppsBody.items) ? oppsBody.items
                      : (Array.isArray(oppsBody) ? oppsBody : []);
          var oppName = $page.variables.estOpportunityName || '';
          var oppRow  = oppRows.find(function (o) { return (o.opportunity_name || '') === oppName; });
          var d10     = function (v) { return v ? String(v).substring(0, 10) : ''; };
          $page.variables.estOppStartDate = oppRow ? d10(oppRow.opportunity_start_date) : '';
          $page.variables.estOppEndDate   = oppRow ? d10(oppRow.opportunity_end_date)   : '';
        } catch (oppErr) {
          console.warn('[detailChain] opportunity date lookup non-fatal:', oppErr && oppErr.message);
        }

        // ── TYPED VARIABLE (deep KO sub-observables; isolated so any failure
        //    here cannot roll back the flat-variable assignments above) ─────────
        try {
          $page.variables.estimation.estimation_id     = src.estimationId      || src.estimation_id      || 0;
          $page.variables.estimation.estimation_number = src.estimationNumber  || src.estimation_number  || '';
          $page.variables.estimation.client_name       = src.clientName        || src.client_name        || '';
          $page.variables.estimation.opportunity_name  = src.opportunityName   || src.opportunity_name   || '';
          $page.variables.estimation.revenue_model     = src.model             || src.revenue_model      || '';
          $page.variables.estimation.currency_code     = src.currencyCode      || src.currency_code      || '';
          $page.variables.estimation.contract_number   = src.contractNumber    || src.contract_number    || '';
          $page.variables.estimation.project_number    = src.projectNumber     || src.project_number     || src.projectId || src.project_id || '';
          $page.variables.estimation.start_date        = sd;
          $page.variables.estimation.end_date          = ed;
          $page.variables.estimation.transition_end_date = src.transitionEndDate || src.transition_end_date || src.transition_end || '';
          $page.variables.estimation.duration_months   = durMonths || 0;
          $page.variables.estimation.version_no        = src.versionNo         || src.version_no         || '';
          $page.variables.estimation.status            = src.status            || '';
          $page.variables.estimation.created_by        = src.createdBy         || src.created_by         || '';
          $page.variables.estimation.created_on        = src.createdOn         || src.created_on         || '';
          $page.variables.estimation.total_cost        = tcost;
          $page.variables.estimation.gross_revenue     = grev;
          $page.variables.estimation.gross_margin      = gm;
          $page.variables.estimation.gross_margin_pct  = gmPct;
        } catch (typedVarErr) {
          // typed-variable assignment unsupported in this VB runtime — flat vars above are sufficient
        }

        var rlsItems   = Array.isArray(src.rls)          ? src.rls          : [];
        $page.variables.rlsADP.data  = rlsItems;
        var rlsBody = (rlsCountResp && rlsCountResp.ok) ? (rlsCountResp.body || {}) : {};
        $page.variables.rlsCount = rlsBody.count || rlsItems.length || src.rlsCount || src.rls_count || 0;

        var otherItems = Array.isArray(src.other_costs) ? src.other_costs : [];
        $page.variables.otherCostsADP.data = otherItems;

        /* Count from dedicated OCR endpoint (getEstimationById does not embed other_costs) */
        var ocrBody  = (ocrCountResp && ocrCountResp.ok) ? (ocrCountResp.body || {}) : {};
        if (typeof ocrBody === 'string') { try { ocrBody = JSON.parse(ocrBody); } catch(e) { ocrBody = {}; } }
        var ocrItems = Array.isArray(ocrBody.items) ? ocrBody.items
                     : (Array.isArray(ocrBody) ? ocrBody : []);
        $page.variables.otherCostCount = ocrItems.length || otherItems.length;

        var volItems   = Array.isArray(src.volume_lines) ? src.volume_lines : [];
        $page.variables.volumeLinesADP.data = volItems;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: err.message || 'Failed to load estimation details.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadEstimationDetailChain;
});
