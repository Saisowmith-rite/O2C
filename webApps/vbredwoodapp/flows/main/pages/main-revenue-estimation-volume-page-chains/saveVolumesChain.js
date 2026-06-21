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

        // ── Step 5: Reload est_revenue from DB and rebuild list rows ─────────
        try {
          var vmResp = await Actions.callRest(context, {
            endpoint:  'oc_estimation/getAllVolMonthly',
            uriParams: { id: estimationId }
          });
          if (vmResp.ok) {
            var vmb = vmResp.body;
            if (typeof vmb === 'string') { try { vmb = JSON.parse(vmb); } catch (ex) { vmb = {}; } }
            var vmRows = (vmb && Array.isArray(vmb.items)) ? vmb.items : [];
            // Build map: rate_card_line_id → monthKey → { v, r }
            var revMap = {};
            vmRows.forEach(function (row) {
              var rcId = row.rate_card_line_id;
              if (!rcId) return;
              if (!revMap[rcId]) revMap[rcId] = {};
              var mk2 = row.period_year + '-' + (row.period_month < 10 ? '0' : '') + row.period_month;
              revMap[rcId][mk2] = { v: row.est_volume, r: row.est_revenue };
            });
            // Patch r on volLines in-place
            volLines.forEach(function (vl) {
              var lineMap = revMap[vl.line_id] || {};
              months.forEach(function (mo) {
                var mk2 = mo.key;
                var dbEntry = lineMap[mk2];
                if (!dbEntry) return;
                if (!vl.monthly[mk2]) vl.monthly[mk2] = { v: null, r: null, m: false };
                vl.monthly[mk2].r = dbEntry.r;
              });
            });
            // Rebuild ADP with fresh revenue (inline — $page.functions not accessible in chains)
            $page.variables.volLines = volLines;
            $page.variables.listRowsADP.data = volLines.map(function (line, li) {
              var fk = line.months[0];
              var ev = (fk && line.monthly[fk]) ? line.monthly[fk].v : null;
              var total = 0;
              line.months.forEach(function (mk) { var m = line.monthly[mk] || {}; total += (m.r != null ? m.r : 0); });
              return {
                line_id: line.line_id, line_idx: li,
                item_name: line.item_name || '—', unit_name: line.unit_name || '—',
                baseline_total: line.baseline || 0,
                est_volume: (ev == null ? null : Number(ev)),
                total_est_revenue: total
              };
            });
          }
        } catch (reloadErr) {
          console.warn('[saveVolumesChain] revenue reload failed (non-fatal):', reloadErr && (reloadErr.message || reloadErr));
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
