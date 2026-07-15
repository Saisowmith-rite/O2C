/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class calculateMonthlyHeadcountChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var startRaw = $page.variables.newRls_effStart;
      var endRaw   = $page.variables.newRls_effEnd;
      var transRaw = $page.variables.newRls_transEnd;
      var resCount = parseFloat($page.variables.newRls_resCount)  || 1;
      var allocPct = parseFloat($page.variables.newRls_allocPct)  || 100;
      var corpRate = parseFloat($page.variables.newRls_corpRate)  || 0;
      var billRate = parseFloat($page.variables.newRls_billRate)  || 0;
      var billHrs  = parseFloat($page.variables.newRls_billHrsDay)|| 8;

      function clear() {
        $page.variables.newRls_headcountYears    = [];
        $page.variables.newRls_hcView            = [];
        $page.variables.newRls_hcYearOptions     = [];
        $page.variables.newRls_hcYearFilter      = '';
        $page.variables.newRls_hasHeadcount      = false;
        $page.variables.newRls_totalCost         = '';
        $page.variables.newRls_totalRevenue      = '';
      }

      if (!startRaw || !endRaw) { clear(); return; }

      try {

        function parseDate(raw) {
          var s = raw.substring(0, 10).split('-');
          return { year: parseInt(s[0], 10), month: parseInt(s[1], 10), day: parseInt(s[2], 10) };
        }

        function daysInMonth(year, month) {
          var dim = [0, 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
          if (month === 2 && ((year % 4 === 0 && year % 100 !== 0) || year % 400 === 0)) return 29;
          return dim[month];
        }

        function monthLabel(year, month) {
          var names = ['', 'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
          return names[month] + ' ' + String(year).slice(2);
        }

        function fieldName(label) {
          return label.toLowerCase().replace(' ', '_');
        }

        var start    = parseDate(startRaw);
        var end      = parseDate(endRaw);
        var transEnd = transRaw ? parseDate(transRaw) : null;

        if (end.year < start.year || (end.year === start.year && end.month < start.month)) {
          clear(); return;
        }

        /* Build flat list of all months. The AUTO headcount is a whole number
           (round(resCount × alloc% × proration)); a manual per-month override may be a
           decimal (2 dp) and may be 0 — the override paths clamp to 0..cap below. */
        var months = [];
        var cy = start.year, cm = start.month, mIdx = 0;
        var capHc = resCount;   // cap = Resource Count (a manual override may go up to it)
        $page.variables.newRls_resCountNum = capHc;   // cap for the editable HC inputs

        while (cy < end.year || (cy === end.year && cm <= end.month)) {
          var dim = daysInMonth(cy, cm);
          var hc;

          if (cy === start.year && cm === start.month && cy === end.year && cm === end.month) {
            hc = ((end.day - start.day + 1) / dim) * resCount * (allocPct / 100);
          } else if (cy === start.year && cm === start.month) {
            hc = ((dim - start.day + 1) / dim) * resCount * (allocPct / 100);
          } else if (cy === end.year && cm === end.month) {
            hc = (end.day / dim) * resCount * (allocPct / 100);
          } else {
            hc = resCount * (allocPct / 100);
          }

          hc = Math.round(hc);
          if (hc > capHc) hc = capHc;
          if (hc < 1) hc = 1;
          mIdx++;
          var lbl = monthLabel(cy, cm);

          months.push({
            label:        lbl,
            field:        fieldName(lbl),
            year:         cy,
            periodYear:   cy,
            periodMonth:  cm,
            monthIndex:   mIdx,
            value:        String(hc),
            hcRaw:        hc,
            isOverride:   'N',
            isTransition: transEnd
              ? (cy < transEnd.year || (cy === transEnd.year && cm <= transEnd.month))
              : false
          });

          cm++;
          if (cm > 12) { cm = 1; cy++; }
        }

        if (months.length === 0) { clear(); return; }

        /* Overlay stored monthly-headcount overrides (is_override='Y') when editing an
           existing line, so persisted values survive reload. Fetched once per line and
           cached in newRls_ovrLineId / newRls_ovrMap. */
        var editRow    = $page.variables.editRlsRow;
        var editLineId = editRow && editRow.line_id;
        if (editLineId) {
          if ($page.variables.newRls_ovrLineId !== editLineId) {
            var ovr = {};
            try {
              /* Cache-busted direct fetch — Actions.callRest returns a stale 304 from VB
                 offline-persistence after a save, so reopening the dialog would show the
                 pre-edit overrides. A unique ?nocache= forces a fresh read. */
              var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
              var mFetch = await fetch(ORDS_BASE + '/oc/estimations/' + $page.variables.estimationId + '/rls/' + editLineId + '/monthly?nocache=' + Date.now(),
                { credentials: 'include', headers: { 'Accept': 'application/json' } });
              var mBody = mFetch.ok ? await mFetch.json() : null;
              if (mBody) {
                ((mBody.items) || []).forEach(function (row) {
                  if (String(row.is_override) === 'Y') {
                    ovr[Number(row.period_year) + '-' + Number(row.period_month)] = Number(row.headcount) || 0;
                  }
                });
              }
            } catch (e) { /* no overrides available */ }
            $page.variables.newRls_ovrMap    = ovr;
            $page.variables.newRls_ovrLineId = editLineId;
          }
          var ovrMap = $page.variables.newRls_ovrMap || {};
          months.forEach(function (m) {
            var k = m.periodYear + '-' + m.periodMonth;
            if (Object.prototype.hasOwnProperty.call(ovrMap, k)) {
              var v = Math.round(ovrMap[k] * 100) / 100; if (v > capHc) v = capHc; if (v < 0) v = 0;
              m.value = String(v); m.hcRaw = v; m.isOverride = 'Y';
            }
          });
        } else {
          $page.variables.newRls_ovrLineId = null;
          $page.variables.newRls_ovrMap    = {};
        }

        /* Group into year bands */
        var transMonths  = transEnd ? months.filter(function(m) { return m.isTransition;  }) : [];
        var normalMonths = transEnd ? months.filter(function(m) { return !m.isTransition; }) : months;

        var yearGroups = [];
        if (transMonths.length > 0) {
          yearGroups.push({ yearLabel: 'YEAR 0 (TRANSITION)', months: transMonths });
        }
        /* Bucket the remaining months by CALENDAR YEAR (Jan–Dec) so each band ends
           at the year-end (e.g. Jun→Dec) instead of rolling 12 months from the
           start date (Jun→May). Matches the Financial Summary's calendar grouping. */
        var byCal = {}, calOrder = [];
        normalMonths.forEach(function(m) {
          if (!byCal[m.year]) { byCal[m.year] = []; calOrder.push(m.year); }
          byCal[m.year].push(m);
        });
        var yn = 1;
        calOrder.forEach(function(yr) {
          yearGroups.push({ yearLabel: 'YEAR ' + yn, months: byCal[yr] });
          yn++;
        });

        /* Totals: sum(hc × bill_hrs/day × 21 working days × rate) — PRESERVED */
        var workDays     = 21;
        var totalHC      = months.reduce(function(s, m) { return s + m.hcRaw; }, 0);
        var totalCost    = totalHC * billHrs * workDays * corpRate;
        var totalRevenue = totalHC * billHrs * workDays * billRate;

        function fmt(n) {
          return n > 0 ? n.toLocaleString('en-IN', { maximumFractionDigits: 0 }) : '—';
        }

        /* Year-first hierarchical output: one entry per year band, each carrying
           its own months[] for the expand-to-month drill-down (Option 1).
           Per-band cost/revenue use the same Σhc × billHrs × 21 × rate formula at
           band scope, so they reconcile to the grand totals below. */
        var yearsOut = yearGroups.map(function(yg, gi) {
          var groupId  = 'yr' + gi;
          var bandHC   = yg.months.reduce(function(s, m) { return s + m.hcRaw; }, 0);
          var bandCost = bandHC * billHrs * workDays * corpRate;
          var bandRev  = bandHC * billHrs * workDays * billRate;
          var avgHC    = yg.months.length ? Math.round((bandHC / yg.months.length) * 100) / 100 : 0;
          return {
            groupId:      groupId,
            yearLabel:    yg.yearLabel,
            monthsCount:  yg.months.length,
            avgHeadcount: avgHC.toFixed(2),
            cost:         fmt(bandCost),
            revenue:      fmt(bandRev),
            firstOpen:    gi === 0,
            months: yg.months.map(function(m, mi) {
              return { monthId: groupId + '_m' + mi, label: m.label, value: m.value,
                       periodYear: m.periodYear, periodMonth: m.periodMonth,
                       monthIndex: m.monthIndex, isOverride: m.isOverride || 'N' };
            })
          };
        });

        /* Set data BEFORE hasHeadcount so the section is ready when it renders */
        $page.variables.newRls_headcountYears = yearsOut;

        /* Year-filter dropdown options; keep current selection if still valid,
           otherwise default to the first year band (compact view). */
        var hcOptions = yearsOut.map(function (y) { return { value: y.groupId, label: y.yearLabel }; });
        hcOptions.push({ value: 'all', label: 'All Years' });
        $page.variables.newRls_hcYearOptions = hcOptions;
        var validIds = hcOptions.map(function (o) { return o.value; });
        if (validIds.indexOf($page.variables.newRls_hcYearFilter) < 0) {
          $page.variables.newRls_hcYearFilter = hcOptions[0].value;
        }

        $page.variables.newRls_hasHeadcount   = true;

        $page.variables.newRls_totalCost    = fmt(totalCost);
        $page.variables.newRls_totalRevenue = fmt(totalRevenue);

        /* Build the editable view (page-variable array) for the selected year. */
        await Actions.callChain(context, { chain: 'buildHcViewChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Head Count Error',
          message: err.message || 'Failed to calculate headcount breakdown.',
          type: 'error',
          displayMode: 'transient'
        });
        clear();
      }
    }
  }

  return calculateMonthlyHeadcountChain;
});
