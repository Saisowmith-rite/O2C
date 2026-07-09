/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveVolumesChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var estimationId = $page.variables.estimationId;
      var volLines     = $page.variables.volLines || [];
      var months       = $page.variables.months   || [];

      console.log('[saveVolumesChain] fired — estimationId:', estimationId, '| volLines.length:', volLines.length, '| months.length:', months.length);

      if (!estimationId || !volLines.length) {
        console.warn('[saveVolumesChain] early exit — estimationId or volLines missing');
        return;
      }

      $page.variables.isSaving = true;

      try {
        var user = $application.variables.currentEmail || $application.variables.userName || 'system';

        // Read session storage up front — it is the most recent explicit user
        // input (saveUniformToSession / saveMonthToSession write here) and
        // bypasses any VBCS reactive-proxy snapshot issue where $page.variables
        // may not reflect mutations made to nested objects.
        var sessionData = {};
        try {
          var rawSess = window.sessionStorage.getItem('volEst_' + estimationId);
          if (rawSess) sessionData = JSON.parse(rawSess);
        } catch (e) {}

        // ── Step 1: Register rate card lines as estimation vol-lines ─────────
        // MERGE on (estimation_id, line_no) — safe to call repeatedly.
        var upsertResp = await Actions.callRest(context, {
          endpoint:  'oc_estimation/upsertVolLines',
          uriParams: { id: estimationId },
          body: {
            user: user,
            lines: volLines.map(function(line) {
              // Typed list-cell volume (migration 64, MONTHLY_ESTIMATED_VOLUME):
              // session marker first, in-memory line as fallback. Sent as
              // explicit null to clear.
              var sessLine = sessionData[line.line_id] || {};
              var uniformV = (sessLine.__uniform !== undefined) ? sessLine.__uniform
                           : (line.uniformVolume != null ? line.uniformVolume : null);
              return {
                lineNo:                 line.line_no,
                itemId:                 line.item_id,
                unitId:                 line.unit_id,
                rateCardLineId:         line.line_id,  // oc_rc_vol_line.LINE_ID
                monthlyEstimatedVolume: (uniformV != null ? Number(uniformV) : null)
              };
            })
          }
        });

        if (!upsertResp.ok) {
          throw new Error((upsertResp.body && upsertResp.body.error) || 'Failed to register vol-lines (HTTP ' + upsertResp.status + ')');
        }

        // ── Step 2: Get DB line_ids (keyed by rate_card_line_id) ────────────
        var linesResp = await Actions.callRest(context, {
          endpoint:  'oc_estimation/getVolLines',
          uriParams: { id: estimationId }
        });

        if (!linesResp.ok) {
          throw new Error('Failed to fetch vol-line IDs after upsert');
        }

        var dbLines = (linesResp.body && linesResp.body.items) || [];
        // Map: rate_card_line_id → DB line_id
        var rcLineToDbLine = {};
        dbLines.forEach(function(dl) {
          if (dl.rate_card_line_id) rcLineToDbLine[dl.rate_card_line_id] = dl.line_id;
        });

        // ── Step 3: Save monthly volumes for each line ───────────────────────
        // (sessionData was read before Step 1 — session wins over the proxy.)
        var errors = [];
        for (var i = 0; i < volLines.length; i++) {
          var vl     = volLines[i];
          var dbId   = rcLineToDbLine[vl.line_id];
          if (!dbId) { errors.push('No DB line_id for ' + vl.item_name); continue; }

          var sessLine = sessionData[vl.line_id] || {};

          // Build months payload
          var monthsPayload = [];
          months.forEach(function(m, idx) {
            var entry    = vl.monthly[m.key] || {};
            var sessEntry = sessLine[m.key];
            // Session storage is the most recent explicit user input; proxy is fallback.
            var vol = (sessEntry && sessEntry.v != null) ? sessEntry.v
                    : (entry.v != null ? entry.v : null);
            var rev = (sessEntry && sessEntry.r != null) ? sessEntry.r
                    : (entry.r != null ? entry.r : null);
            console.log('[saveVolumesChain] line', (vl.item_name || vl.line_id), 'month', m.key,
              '| sess.v:', sessEntry ? sessEntry.v : 'no-sess',
              '| entry.v:', entry.v, '| vol:', vol, '| rev:', rev);
            var parts = m.key.split('-');
            monthsPayload.push({
              periodYear:  parseInt(parts[0], 10),
              periodMonth: parseInt(parts[1], 10),
              monthIndex:  idx + 1,
              estVolume:   (vol != null) ? Number(vol) : null,
              estRevenue:  (rev != null) ? Number(rev) : null
            });
          });

          var saveResp = await Actions.callRest(context, {
            endpoint:  'oc_estimation/saveVolMonthly',
            uriParams: { id: estimationId, line_id: dbId },
            body:      { user: user, months: monthsPayload }
          });

          if (!saveResp.ok) {
            errors.push(vl.item_name + ': ' + ((saveResp.body && saveResp.body.error) || 'HTTP ' + saveResp.status));
          }
        }

        if (errors.length) {
          throw new Error('Partial save errors: ' + errors.join('; '));
        }

        // ── Step 4: Recompute P&L via direct fetch (same as loadCalcBreakdownChain)
        // Actions.callRest is not used here because computePnl is not in the VBCS
        // service catalog — direct fetch mirrors the pattern that is confirmed to work.
        var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
        try {
          await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ actor: user, comments: '' })
          });
        } catch (pnlErr) {
          console.warn('[saveVolumesChain] save/pnl failed (non-fatal):', pnlErr && (pnlErr.message || pnlErr));
        }

        // ── Step 4b: Refresh P&L summary cards from DB ───────────────────────
        try {
          var pnlResp = await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl', {
            credentials: 'include', headers: { 'Accept': 'application/json' }
          });
          if (pnlResp.ok) {
            var pnlJson = await pnlResp.json();
            var pnlRows = Array.isArray(pnlJson.items) ? pnlJson.items : [];
            var grossRev = 0, totalCost = 0, grossMargin = 0;
            pnlRows.forEach(function(r) {
              grossRev    += (r.gross_revenue  != null ? Number(r.gross_revenue)  : 0);
              totalCost   += (r.total_cost     != null ? Number(r.total_cost)     : 0);
              grossMargin += (r.gross_margin   != null ? Number(r.gross_margin)   : 0);
            });
            $page.variables.grossRevenue   = Math.round(grossRev    * 100) / 100;
            $page.variables.totalCost      = Math.round(totalCost   * 100) / 100;
            $page.variables.grossMarginPct = grossRev !== 0 ? Math.round(grossMargin / grossRev * 10000) / 100 : 0;
          }
        } catch (pnlFetchErr) {
          console.warn('[saveVolumesChain] pnl refresh failed (non-fatal):', pnlFetchErr && (pnlFetchErr.message || pnlFetchErr));
        }

        // ── Step 5: Reload — fire loadVolumeChain via reactive trigger ───────
        $page.variables.reloadTrigger = ($page.variables.reloadTrigger || 0) + 1;

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: 'Volumes saved and P&L recomputed.',
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed',
          message: err.message || 'Could not save volumes.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isSaving = false;
      }
    }
  }

  return saveVolumesChain;
});
