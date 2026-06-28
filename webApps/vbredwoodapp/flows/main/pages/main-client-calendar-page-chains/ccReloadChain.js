/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  const DOW = ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'];
  function pad(n) { return (n < 10 ? '0' : '') + n; }

  /**
   * Builds the calendar grid for the selected client + location + period. The
   * calendar is maintained exclusively in O2C: every day of the month is shown
   * with a default (weekdays = Working, weekends = Holiday), and any saved
   * OC_CLIENT_CALENDAR entries (set via the per-day "Set Day" action) overlay
   * those defaults — preserving the holiday type/description.
   */
  class ccReloadChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var client = $page.variables.selectedClient;
      var loc = $page.variables.selectedLocation;
      var yr = $page.variables.ccYear;
      var mo = $page.variables.ccMonth;
      var custId = ($page.variables.ccClientMap || {})[client];
      var ctryId = ($page.variables.ccCountryMap || {})[loc];

      $page.variables.calendarTitle = 'Holiday Calendar — ' + MON[mo - 1] + ' ' + yr + ' · ' +
                                      (client || '—') + ' · ' + (loc || '—');

      if (custId == null || ctryId == null) {
        $page.variables.calendarADP.data = [];
        return;
      }

      // Saved entries for this client/location/month, keyed by ISO date.
      var dbMap = {};
      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getClientCalendar',
          uriParams: { customerId: custId, countryId: ctryId, year: yr, month: mo }
        });
        var items = (response.ok && response.body.items) ? response.body.items : [];
        items.forEach(function (r) {
          var iso = String(r.cal_date).substring(0, 10);
          dbMap[iso] = { work: r.is_workday === 'Y', desc: r.description };
        });
      } catch (err) {
        if (err.name === 'AbortError') return;
      }

      // Emit every day of the month; overlay saved entries on top of defaults.
      var daysInMonth = new Date(yr, mo, 0).getDate();
      var rows = [];
      for (var d = 1; d <= daysInMonth; d++) {
        var iso = yr + '-' + pad(mo) + '-' + pad(d);
        var dow = new Date(yr, mo - 1, d).getDay();
        var isWeekend = (dow === 0 || dow === 6);
        var work = !isWeekend;
        var desc = isWeekend ? 'Weekend' : 'Working Day';
        if (dbMap[iso]) {
          work = dbMap[iso].work;
          desc = dbMap[iso].desc || (work ? 'Working Day' : 'Holiday');
        }
        rows.push({
          rowKey:   iso,
          iso:      iso,
          date:     pad(d) + '-' + MON[mo - 1] + '-' + yr,
          day:      DOW[dow],
          location: loc,
          desc:     desc,
          work:     work
        });
      }
      $page.variables.calendarADP.data = rows;
    }
  }

  return ccReloadChain;
});
