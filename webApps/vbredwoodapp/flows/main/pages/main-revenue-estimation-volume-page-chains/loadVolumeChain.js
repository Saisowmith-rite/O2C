/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var MONTH_NAMES = ['', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  function pad2(n) { return (n < 10 ? '0' : '') + n; }
  function parseYM(raw) {
    var s = String(raw).substring(0, 10).split('-');
    return { year: parseInt(s[0], 10), month: parseInt(s[1], 10) };
  }

  /* One row per volume line, pulling the selected period's monthly values. */
  function buildRows(volLinesData, period) {
    return (volLinesData || []).map(function(line) {
      var m = (line.monthly && line.monthly[period]) || null;
      return {
        line_id:         line.line_id,
        item_name:       line.item_name || '—',
        unit_name:       line.unit_name || '—',
        baseline_volume: null,
        est_volume:      m && m.est_volume  != null ? Number(m.est_volume)  : null,
        est_revenue:     m && m.est_revenue != null ? Number(m.est_revenue) : null
      };
    });
  }

  class loadVolumeChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        /* Backfill header / dates if they were not passed as nav params */
        var startRaw = $page.variables.startDate;
        var endRaw   = $page.variables.endDate;
        if (!startRaw || !endRaw || !$page.variables.clientName) {
          try {
            var estResp = await Actions.callRest(context, {
              endpoint: 'oc_estimation/getEstimationById',
              uriParams: { id: estimationId }
            });
            if (estResp.ok) {
              var eb = estResp.body;
              if (typeof eb === 'string') { try { eb = JSON.parse(eb); } catch (e) { eb = {}; } }
              startRaw = startRaw || eb.startDate || eb.start_date || '';
              endRaw   = endRaw   || eb.endDate   || eb.end_date   || '';
              $page.variables.startDate      = startRaw;
              $page.variables.endDate        = endRaw;
              $page.variables.transEndDate   = $page.variables.transEndDate   || eb.transitionEndDate || eb.transition_end_date || '';
              $page.variables.clientName      = $page.variables.clientName      || eb.clientName      || eb.client_name      || '';
              $page.variables.opportunityName = $page.variables.opportunityName || eb.opportunityName || eb.opportunity_name || '';
              $page.variables.revenueModel    = $page.variables.revenueModel    || eb.model           || eb.revenue_model    || '';
              $page.variables.currencyCode    = $page.variables.currencyCode    || eb.currencyCode    || eb.currency_code    || 'INR';
              $page.variables.contractNumber  = $page.variables.contractNumber  || eb.contractNumber  || eb.contract_number  || '';
              $page.variables.projectNumber   = $page.variables.projectNumber   || eb.projectNumber   || eb.project_number   || '';
            }
          } catch (e) { /* continue with whatever we have */ }
        }

        /* 1. Volume lines */
        var linesResp = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getVolLines',
          uriParams: { id: estimationId }
        });
        var linesBody = (linesResp && linesResp.ok) ? (linesResp.body || {}) : {};
        if (typeof linesBody === 'string') { try { linesBody = JSON.parse(linesBody); } catch (e) { linesBody = {}; } }
        var lines = Array.isArray(linesBody.items) ? linesBody.items
                  : (Array.isArray(linesBody) ? linesBody : []);

        /* 2. Monthly grid per line (parallel) */
        var monthlyResults = await Promise.all(lines.map(function(l) {
          return Actions.callRest(context, {
            endpoint: 'oc_estimation/getVolMonthly',
            uriParams: { id: estimationId, line_id: l.line_id }
          }).then(function(r) { return r; }).catch(function() { return null; });
        }));

        var volLinesData = lines.map(function(l, i) {
          var mBody = (monthlyResults[i] && monthlyResults[i].ok) ? (monthlyResults[i].body || {}) : {};
          if (typeof mBody === 'string') { try { mBody = JSON.parse(mBody); } catch (e) { mBody = {}; } }
          var mItems = Array.isArray(mBody.items) ? mBody.items : (Array.isArray(mBody) ? mBody : []);
          var monthly = {};
          mItems.forEach(function(row) {
            var key = row.period_year + '-' + pad2(Number(row.period_month));
            monthly[key] = { est_volume: row.est_volume, est_revenue: row.est_revenue };
          });
          return {
            line_id:   l.line_id,
            item_name: l.item_name,
            unit_name: l.unit_name,
            monthly:   monthly
          };
        });
        $page.variables.volLinesData = volLinesData;

        /* 3. Period options from project start → end */
        var monthOpts = [];
        if (startRaw && endRaw) {
          var s = parseYM(startRaw), e = parseYM(endRaw);
          var cy = s.year, cm = s.month;
          while (cy < e.year || (cy === e.year && cm <= e.month)) {
            monthOpts.push({ value: cy + '-' + pad2(cm), label: MONTH_NAMES[cm] + ' ' + cy });
            cm++; if (cm > 12) { cm = 1; cy++; }
          }
        }
        $page.variables.monthOptions.data = monthOpts;

        /* 4. Default to the first period and render its rows */
        var period = (monthOpts.length > 0) ? monthOpts[0].value : '';
        $page.variables.selectedPeriod = period;
        $page.variables.volRowsADP.data = buildRows(volLinesData, period);

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: (err && err.message) || 'Failed to load Volume Based Revenue Calculation.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadVolumeChain;
});
