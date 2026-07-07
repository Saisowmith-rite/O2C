/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Upserts calendar days via ORDS (POST calendar). Supports a single date or a
   * date range filtered by weekday (e.g. Mon–Fri for a work-week), upserting each
   * matching day. Client/location names are resolved to customer_id / country_id
   * via the lookup maps.
   */
  class saveCalEntryChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'VBCS_USER';
      var rec = $page.variables.newCalEntry || {};

      // Required fields — inline via the dialog's oj-validation-group.
      if (!$page.functions.checkValidationGroup('calTracker')) {
        return;
      }

      var custId = ($page.variables.ccClientMap || {})[rec.client];
      var ctryId = ($page.variables.ccCountryMap || {})[rec.location];
      if (custId == null || ctryId == null) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation', message: 'Could not resolve client/location to master records.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      // --- Date helpers (UTC-based to avoid timezone drift on iteration) ---
      var isoOf = function (v) { return String(v || '').substring(0, 10); };
      var toUtc = function (iso) { var p = iso.split('-'); return new Date(Date.UTC(+p[0], +p[1] - 1, +p[2])); };
      var fmt = function (d) { return d.toISOString().substring(0, 10); };

      // --- Build the list of dates to upsert ---
      var dates = [];
      if (rec.mode === 'range') {
        var from = isoOf(rec.dateFrom);
        var to = isoOf(rec.dateTo);
        if (!from || !to) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Validation', message: 'Select both From and To dates.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }
        if (from > to) { var tmp = from; from = to; to = tmp; } // yyyy-mm-dd compares lexically

        var wk = (rec.weekdays || []).map(String);
        if (!wk.length) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Validation', message: 'Select at least one weekday to apply.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }

        var cur = toUtc(from);
        var end = toUtc(to);
        var guard = 0; // cap at ~2 years to avoid a runaway loop
        while (cur <= end && guard < 750) {
          if (wk.indexOf(String(cur.getUTCDay())) >= 0) { dates.push(fmt(cur)); }
          cur.setUTCDate(cur.getUTCDate() + 1);
          guard++;
        }

        if (!dates.length) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Validation', message: 'No dates match the selected weekdays in that range.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }
      } else {
        var iso = isoOf(rec.date);
        if (!iso) { return; }
        dates = [iso];
      }

      var isWorkday = rec.workday === 'Yes' ? 'Y' : 'N';
      var description = (rec.description && String(rec.description).trim())
        ? String(rec.description).trim()
        : (rec.workday === 'Yes' ? 'Working Day' : 'Holiday');

      var ok = 0;
      var failed = [];
      for (var i = 0; i < dates.length; i++) {
        var calDate = dates[i];
        try {
          const resp = await Actions.callRest(context, {
            endpoint: 'oc_accrual/upsertCalendarEntry',
            body: {
              customerId: custId, countryId: ctryId,
              calDate: calDate, isWorkday: isWorkday,
              description: description,
              createdBy: actor
            }
          });
          if (!resp.ok) {
            throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
          }
          ok++;
        } catch (err) {
          failed.push(calDate);
        }
      }

      $page.variables.selectedLocation = rec.location;
      $page.variables.selectedClient = rec.client;

      if (ok > 0) {
        document.getElementById('calEntryDialog').close();
        await Actions.callChain(context, { chain: 'ccReloadChain' });
      }

      if (failed.length && ok > 0) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Partially Saved',
          message: 'Saved ' + ok + ' of ' + dates.length + ' day(s) for ' + rec.location + '. Failed: ' + failed.join(', ') + '.',
          type: 'warning', displayMode: 'transient'
        });
      } else if (failed.length) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed', message: 'Failed to save calendar entries for ' + rec.location + '.',
          type: 'error', displayMode: 'transient'
        });
      } else {
        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: ok === 1
            ? 'Calendar entry for ' + dates[0] + ' (' + rec.location + ') saved.'
            : ok + ' calendar entries (' + rec.location + ') saved.',
          type: 'confirmation', displayMode: 'transient'
        });
      }
    }
  }

  return saveCalEntryChain;
});
