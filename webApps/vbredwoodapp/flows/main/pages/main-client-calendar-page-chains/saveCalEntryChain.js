/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const MONTHS = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
  const DAYS = ['Sunday','Monday','Tuesday','Wednesday','Thursday','Friday','Saturday'];

  class saveCalEntryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rec = $page.variables.newCalEntry || {};

      if (!rec.client || !rec.location || !rec.date) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Client, Location and Date are required.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var iso = String(rec.date).substring(0, 10);
      var parts = iso.split('-');
      var jsDate = new Date(parseInt(parts[0], 10), parseInt(parts[1], 10) - 1, parseInt(parts[2], 10));
      var disp = parts[2] + '-' + MONTHS[parseInt(parts[1], 10) - 1] + '-' + parts[0];
      var work = rec.workday === 'Yes';

      var ccData = $page.variables.CC_DATA;
      var client = ccData[rec.client];
      if (!client) { client = { opps: [], locations: {} }; ccData[rec.client] = client; }
      if (!client.locations[rec.location]) client.locations[rec.location] = [];

      var arr = client.locations[rec.location];
      var existing = arr.find(function (r) { return r.date === disp; });
      if (existing) {
        existing.work = work;
        existing.desc = work ? 'Working Day' : 'Holiday';
      } else {
        arr.push({ date: disp, day: DAYS[jsDate.getDay()], desc: work ? 'Working Day' : 'Holiday', work: work });
        arr.sort(function (a, b) {
          return parseInt(a.date.substring(0, 2), 10) - parseInt(b.date.substring(0, 2), 10);
        });
      }

      document.getElementById('calEntryDialog').close();

      // switch the view to the saved entry's client + location, then refresh
      $page.variables.selectedLocation = rec.location;
      $page.variables.selectedClient = rec.client;
      await Actions.callChain(context, { chain: 'ccReloadChain' });

      await Actions.fireNotificationEvent(context, {
        summary: 'Saved',
        message: 'Calendar entry for ' + disp + ' (' + rec.location + ') saved.',
        type: 'confirmation', displayMode: 'transient'
      });
    }
  }

  return saveCalEntryChain;
});
