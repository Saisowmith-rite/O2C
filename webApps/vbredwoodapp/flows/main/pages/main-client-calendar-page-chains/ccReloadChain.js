/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const MON = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];

  /**
   * Loads the calendar for the selected client + location + period from ORDS
   * (oc.accrual / OC_CLIENT_CALENDAR). Client/location names are resolved to
   * customer_id / country_id via the lookup maps built in loadCcMastersChain.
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

      var title = 'Holiday Calendar — ' + MON[mo - 1] + ' ' + yr + ' · ' +
                  (client || '—') + ' · ' + (loc || '—');
      $page.variables.calendarTitle = title;

      if (custId == null || ctryId == null) {
        $page.variables.calendarADP.data = [];
        return;
      }

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getClientCalendar',
          uriParams: { customerId: custId, countryId: ctryId, year: yr, month: mo }
        });
        var items = (response.ok && response.body.items) ? response.body.items : [];
        $page.variables.calendarADP.data = items.map(function (r) {
          return {
            rowKey:   loc + '|' + r.cal_date,
            date:     r.cal_date,
            day:      r.day_of_week,
            location: loc,
            desc:     r.description,
            work:     r.is_workday === 'Y'
          };
        });
      } catch (err) {
        if (err.name === 'AbortError') return;
        $page.variables.calendarADP.data = [];
      }
    }
  }

  return ccReloadChain;
});
