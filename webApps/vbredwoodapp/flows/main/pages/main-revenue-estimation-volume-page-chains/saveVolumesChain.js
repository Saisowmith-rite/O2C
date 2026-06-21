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

        // ── Step 1: Register rate card lines as estimation vol-lines ─────────
        // MERGE on (estimation_id, line_no) — safe to call repeatedly.
        var upsertResp = await Actions.callRest(context, {
          endpoint:  'oc_estimation/upsertVolLines',
          uriParams: { id: estimationId },
          body: {
            user: user,
            lines: volLines.map(function(line) {
              return {
                lineNo:          line.line_no,
                itemId:          line.item_id,
                unitId:          line.unit_id,
                rateCardLineId:  line.line_id   // oc_rc_vol_line.LINE_ID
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
        var errors = [];
        for (var i = 0; i < volLines.length; i++) {
          var vl     = volLines[i];
          var dbId   = rcLineToDbLine[vl.line_id];
          if (!dbId) { errors.push('No DB line_id for ' + vl.item_name); continue; }

          // Build months payload — only include months with an entered volume
          var monthsPayload = [];
          months.forEach(function(m, idx) {
            var entry = vl.monthly[m.key] || {};
            // Send all months (null volume is valid — clears the entry)
            var parts = m.key.split('-');
            monthsPayload.push({
              periodYear:  parseInt(parts[0], 10),
              periodMonth: parseInt(parts[1], 10),
              monthIndex:  idx + 1,
              estVolume:   (entry.v != null) ? Number(entry.v) : null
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

        // ── Step 4: Recompute P&L (best-effort — vol save already succeeded) ─
        try {
          await Actions.callRest(context, {
            endpoint:  'oc_estimation/computePnl',
            uriParams: { id: estimationId },
            body:      { user: user }
          });
        } catch (pnlErr) {
          console.warn('[saveVolumesChain] computePnl failed (non-fatal):', pnlErr && (pnlErr.message || pnlErr));
        }

        // ── Step 5: Refresh est_revenue in memory from DB ───────────────────
        try {
          var pad2 = function(n) { return (n < 10 ? '0' : '') + n; };
          var refreshResp = await Actions.callRest(context, {
            endpoint:  'oc_estimation/getAllVolMonthly',
            uriParams: { id: estimationId }
          });
          if (refreshResp.ok) {
            var rBody = refreshResp.body;
            if (typeof rBody === 'string') { try { rBody = JSON.parse(rBody); } catch (e3) { rBody = {}; } }
            var revRows = (rBody && Array.isArray(rBody.items)) ? rBody.items : [];
            var revMap = {};
            revRows.forEach(function(row) {
              var rcId = row.rate_card_line_id;
              if (!rcId) return;
              if (!revMap[rcId]) revMap[rcId] = {};
              revMap[rcId][row.period_year + '-' + pad2(row.period_month)] = row.est_revenue;
            });
            var newVolLines = volLines.map(function(line) {
              var rm = revMap[line.line_id] || {};
              var newMonthly = {};
              Object.keys(line.monthly).forEach(function(mk) {
                newMonthly[mk] = Object.assign({}, line.monthly[mk],
                  { r: (rm[mk] !== undefined ? rm[mk] : line.monthly[mk].r) });
              });
              return Object.assign({}, line, { monthly: newMonthly });
            });
            $page.variables.volLines = newVolLines;
            $page.variables.listRowsADP.data = newVolLines.map(function(line, idx) {
              var firstKey = (line.months || [])[0];
              var ev = (firstKey && line.monthly[firstKey]) ? line.monthly[firstKey].v : null;
              var total = 0;
              (line.months || []).forEach(function(mk) { var m = line.monthly[mk] || {}; total += (m.r != null ? m.r : 0); });
              return {
                line_id: line.line_id, line_idx: idx,
                item_name: line.item_name || '—', unit_name: line.unit_name || '—',
                baseline_total: line.baseline || 0,
                est_volume: (ev == null ? null : Number(ev)),
                total_est_revenue: total
              };
            });
          }
        } catch (e) {
          console.warn('[saveVolumesChain] revenue refresh failed (non-fatal):', e && (e.message || e));
        }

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
