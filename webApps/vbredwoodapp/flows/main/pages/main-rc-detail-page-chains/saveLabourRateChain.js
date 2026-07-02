/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';

  class saveLabourRateChain extends ActionChain {

    /* Persists Labour Rate add/edit/delete immediately instead of staging it in
     * labourRatesData until the next "Save as Draft" click (which was the cause
     * of a role added after the Rate Card's first save silently never reaching
     * the DB, and so never appearing in the RLS Client Role dropdown).
     * Mirrors the labour-lines sync block in saveRateCardChain.js, scoped to
     * just the labour lines so a single Add/Edit/Delete doesn't have to run the
     * full Rate Card save (header validation, milestone sync, etc). */
    async run(context) {
      const { $page, $application } = context;

      var rcId = $page.variables.rateCardId;
      if (!rcId) return; // Rate Card not created yet — stays staged locally until first "Save as Draft"

      var actor = ($application.variables && $application.variables.currentEmail) || 'VBCS';
      var rcUom = ($page.variables.headerRecord && $page.variables.headerRecord.uom) || null;
      var labourLines = $page.variables.labourRatesData || [];

      try {
        var payload = {
          user:  actor,
          lines: labourLines.map(function(lr) {
            return {
              lineId:             lr.lineId          || null,
              roleCatalogueId:    lr.roleCatalogueId ? Number(lr.roleCatalogueId) : null,
              roleName:           lr.clientRole      || '',
              country:            lr.country         || '',
              uom:                lr.uom             || rcUom,
              uomBillRate:        lr.uomBillRate     || 0,
              effectiveStartDate: lr.effStart        || null,
              effectiveEndDate:   lr.effEnd          || null
            };
          })
        };

        var resp = await fetch(ORDS_BASE + '/oc/ratecards/' + rcId + '/labor-lines/sync', {
          method: 'POST', credentials: 'include',
          headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
          body: JSON.stringify(payload)
        });
        if (!resp.ok) {
          var errBody; try { errBody = await resp.json(); } catch (e) { errBody = null; }
          throw new Error((errBody && errBody.error) || 'HTTP ' + resp.status);
        }

        /* Re-fetch so the new/edited row gets its real lineId (needed so a
         * follow-up edit or delete targets the correct DB row, not null). */
        var refreshResp = await fetch(ORDS_BASE + '/oc/ratecards/' + rcId + '/labor-lines', {
          credentials: 'include', headers: { 'Accept': 'application/json' }
        });
        if (refreshResp.ok) {
          var body  = await refreshResp.json();
          var items = (body && body.items) || [];
          var arr = items.map(function(item) {
            var catName  = item.catalogue_role_name || item.role_name  || '';
            var catGrade = item.catalogue_band_grade || item.band_grade || '';
            return {
              id:              item.line_id,
              lineId:          item.line_id,
              roleCatalogueId: item.role_catalogue_id || null,
              clientRole:      catName + (catGrade ? ' (' + catGrade + ')' : ''),
              country:         item.country   || '',
              uom:             item.uom       || '',
              effStart:        item.effective_start_date || null,
              effEnd:          item.effective_end_date   || null,
              uomBillRate:     item.uom_bill_rate        || 0
            };
          });
          var maxId = arr.reduce(function(m, it) { return Math.max(m, it.id || 0); }, 0);
          $page.variables.labourRatesData     = arr;
          $page.variables.labourLinesADP.data = arr;
          $page.variables.labourIdCounter     = maxId + 1;
          $page.variables.labourRatesLoaded   = true;
        }

        /* Push the updated rate immediately to any linked estimation's RLS lines,
         * same as a full Rate Card save does. */
        try {
          await fetch(ORDS_BASE + '/oc/ratecards/' + rcId + '/sync-rls-bill-rates', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ user: actor })
          });
        } catch (rlsSyncErr) {
          console.warn('[saveLabourRateChain] RLS bill rate sync non-fatal:', rlsSyncErr && rlsSyncErr.message);
        }

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Save Failed',
          message: (err && err.message) || 'Could not save the labour rate.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return saveLabourRateChain;
});
