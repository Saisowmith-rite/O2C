/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * "Get Calendar" — pulls the client/location holiday calendar from RitePulse
   * and upserts it into OC_CLIENT_CALENDAR, then reloads the grid.
   *
   *   RitePulse: GET /api/revenue/multiple?filter=client_calendar
   *                   &project_code=<code>&country=<location>
   *   Store:     POST /oc/accrual/calendar   (MERGE upsert, one per day)
   *
   * project_code is derived from the selected Client + Opportunity
   * (ccProjectCodeMap, built in loadCcMastersChain); country = selected Location.
   *
   * CORS: calls RitePulse directly from the browser; RitePulse must allow the
   * VBCS app origin. Server-side alternative documented in
   * docs/ritepulse_resource_sync_mapping.md.
   */
  class ccSyncFromRitePulseChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
      var RP_BASE   = 'https://ritepulse-dev.rite.digital/api/revenue/multiple';
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'RITEPULSE';

      var client = $page.variables.selectedClient;
      var opp    = $page.variables.selectedOpp;
      var loc    = $page.variables.selectedLocation;

      if (!client || !opp || !loc) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Select filters', message: 'Pick Client, Opportunity and Location first.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var projCode = ($page.variables.ccProjectCodeMap || {})[client + '|' + opp];
      if (!projCode) {
        await Actions.fireNotificationEvent(context, {
          summary: 'No project', message: 'No project found for "' + client + '" / "' + opp + '".',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var custId = ($page.variables.ccClientMap || {})[client];
      var ctryId = ($page.variables.ccCountryMap || {})[loc];
      var oppMatch = ($page.variables.ccOppList || []).find(function (o) { return o.opportunity_name === opp; });
      var oppId = oppMatch ? oppMatch.opportunity_id : null;

      try {
        var rpUrl = RP_BASE + '?filter=client_calendar&project_code=' + encodeURIComponent(projCode) +
                    '&country=' + encodeURIComponent(loc);
        var rpResp = await fetch(rpUrl, { method: 'GET', headers: { 'Accept': 'application/json' } });
        if (rpResp.status === 404) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Project not found',
            message: 'Project details not found in your Project Management System.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }
        if (!rpResp.ok) throw new Error('RitePulse HTTP ' + rpResp.status);
        var rows = await rpResp.json();
        if (!Array.isArray(rows) || rows.length === 0) {
          await Actions.fireNotificationEvent(context, {
            summary: 'No calendar', message: 'RitePulse returned no calendar for this selection.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }

        var ok = 0, fail = 0;
        for (var i = 0; i < rows.length; i++) {
          var r = rows[i];
          var iso = String(r.dates).substring(0, 10);
          var body = {
            customerId:    custId,
            countryId:     ctryId,
            opportunityId: oppId,
            calDate:       iso,
            isWorkday:     r.workday_or_not ? 'Y' : 'N',
            description:   r.workday_label || (r.workday_or_not ? 'Working Day' : 'Holiday'),
            createdBy:     actor
          };
          try {
            var resp = await fetch(ORDS_BASE + '/oc/accrual/calendar', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify(body)
            });
            if (resp.ok) { ok++; } else { fail++; }
          } catch (e) { fail++; }
        }

        // Refresh the displayed month from the DB.
        await Actions.callChain(context, { chain: 'ccReloadChain' });

        await Actions.fireNotificationEvent(context, {
          summary: 'Get Calendar',
          message: 'Synced ' + ok + ' day(s)' + (fail ? ', ' + fail + ' failed.' : '.'),
          type: fail ? 'warning' : 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Get Calendar failed',
          message: err.message || 'Could not fetch calendar from RitePulse.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return ccSyncFromRitePulseChain;
});
