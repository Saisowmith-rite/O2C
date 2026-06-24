/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class ccReloadChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var client = $page.variables.selectedClient;
      var loc = $page.variables.selectedLocation;
      var data = ($page.variables.CC_DATA || {})[client];

      if (!data || !data.locations || !data.locations[loc]) {
        $page.variables.calendarADP.data = [];
        $page.variables.calendarTitle = 'Holiday Calendar — Jun 2026 · ' + (client || '—') + ' · ' + (loc || '—');
        return;
      }

      var rows = (data.locations[loc] || []).map(function (r) {
        return { rowKey: loc + '|' + r.date, date: r.date, day: r.day, location: loc, desc: r.desc, work: !!r.work };
      });

      $page.variables.calendarADP.data = rows;
      $page.variables.calendarTitle = 'Holiday Calendar — Jun 2026 · ' + client + ' · ' + loc;
    }
  }

  return ccReloadChain;
});
