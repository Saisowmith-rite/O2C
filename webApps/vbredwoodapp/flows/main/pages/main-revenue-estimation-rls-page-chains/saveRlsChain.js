/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

  class saveRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      var editRow      = $page.variables.editRlsRow;
      var isEdit       = !!(editRow && editRow.line_id);

      /* Client Role is mandatory — without it there is no billing reference on the line. */
      if (!$page.variables.newRls_clientRole) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Please select a Client Role before saving.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      /* Compute next line_no from current data (workaround: DB handler expects lineNo non-null) */
      var nextLineNo;
      if (isEdit) {
        nextLineNo = editRow.line_no;
      } else {
        var existing = ($page.variables.rlsADP && $page.variables.rlsADP.data) || [];
        var maxNo = 0;
        existing.forEach(function(r) { if ((r.line_no || 0) > maxNo) { maxNo = r.line_no; } });
        nextLineNo = maxNo + 1;
      }

      /* Resolve staffed role_id from masterCorpRolesRaw by role_name + grade.
         newRls_roleName is the staffed role (from Corp Rate Master roleNameOptions).
         newRls_clientRole is the client-facing role (may be a name string or numeric id). */
      var corpRoles     = $page.variables.masterCorpRolesRaw || [];
      var staffedName   = $page.variables.newRls_roleName || null;
      var staffedGrade  = $page.variables.newRls_grade    || null;
      var staffedRole   = staffedName
        ? (corpRoles.find(function(r) { return r.role_name === staffedName && (!staffedGrade || r.grade === staffedGrade); }) ||
           corpRoles.find(function(r) { return r.role_name === staffedName; }))
        : null;
      var staffedRoleId = (staffedRole && staffedRole.role_id) ? Number(staffedRole.role_id) : null;

      /* Build line using camelCase keys — matches backend JSON_TABLE PATH definitions */
      var line = {
        lineId:              isEdit ? (editRow.line_id || null) : null,
        lineNo:              nextLineNo,
        roleName:            staffedName,
        roleId:              staffedRoleId || Number($page.variables.newRls_clientRole) || null,
        clientRoleId:        Number($page.variables.newRls_clientRole)            || null,
        clientRoleName:      $page.variables.newRls_clientRole && isNaN(Number($page.variables.newRls_clientRole))
                               ? ($page.variables.newRls_clientRole || null)
                               : null,
        grade:               $page.variables.newRls_grade                         || null,
        description:         $page.variables.newRls_description                  || null,
        resourceType:        $page.variables.newRls_resourceType                  || null,
        billingStatus:       $page.variables.newRls_billingStatus                 || null,
        countryId:           Number($page.variables.newRls_country)               || null,
        city:                $page.variables.newRls_city                          || null,
        resourceCount:       Number($page.variables.newRls_resCount)              || 1,
        allocationPct:       Number($page.variables.newRls_allocPct)              || 100,
        billableHrsPerDay:   Number($page.variables.newRls_billHrsDay)            || 8,
        utilizationPct:      Number($page.variables.newRls_utilizationPct)        || 100,
        billRatePerHr:       $page.variables.newRls_billingStatus === 'Non-Billable'
                               ? 0
                               : (Number($page.variables.newRls_billRate) || null),
        corpRatePerHr:       Number($page.variables.newRls_corpRate)              || null,
        contractorCostPerHr: Number($page.variables.newRls_contractorCost)        || null,
        effStartDate:        $page.variables.newRls_effStart                      || null,
        transitionEndDate:   $page.variables.newRls_transEnd                      || null,
        effEndDate:          $page.variables.newRls_effEnd                        || null
      };

      /* Monthly headcount to persist. The editable cells are oj-input-text two-way
         bound into newRls_hcView, so that page-variable array always holds what the user
         typed — it survives the dialog unmount, so there is no DOM scraping and no race
         with the teardown (#1). Flush those values into the year bands here (independent
         of whether recalcHcTotalsChain has run yet): clamp to 1..Resource Count, and mark
         a month is_override='Y' only when its typed value differs from the band value —
         so untouched auto months are left to compute_pnl's day-count proration (#3). */
      var hcCap  = parseFloat($page.variables.newRls_resCount) || 1;
      var hcYears = $page.variables.newRls_headcountYears || [];
      var hcView  = $page.variables.newRls_hcView || [];

      /* Flush the editable view into the year bands too (harmless when the bands are
         still alive; keeps them consistent as the totals source). Manual head count may
         be a decimal (2 dp) and may be 0 — clamp to 0..cap, do not round to a whole. */
      var hcById = {};
      hcView.forEach(function (it) {
        var n = Math.round(Number(it.value) * 100) / 100;
        if (isNaN(n) || n < 0) n = 0;
        if (n > hcCap) n = hcCap;
        hcById[it.monthId] = String(n);
      });
      hcYears.forEach(function (b) {
        (b.months || []).forEach(function (m) {
          if (Object.prototype.hasOwnProperty.call(hcById, m.monthId) && hcById[m.monthId] !== String(m.value)) {
            m.value = hcById[m.monthId];
            m.isOverride = 'Y';
          }
        });
      });

      /* Collect the overridden months to persist. THE FIX FOR THE REVERT BUG:
         the dialog's on-oj-close resets newRls_headcountYears = [] the moment the
         Save button unmounts the dialog, so a collection that reads only the year
         bands finds nothing and the whole monthly-save is skipped (hcMonths.length
         === 0) — which is why the head count never reached the DB and reopen showed
         the auto value again. newRls_hcView is a plain page variable that is NOT
         cleared on close and the cells' on-value-changed writes the user's typed
         value + isOverride='Y' straight into it, so it always holds the real edit.
         Read from BOTH sources (bands cover every year when still alive; the view
         guarantees the edited/visible year survives teardown) and merge by period. */
      var hcByKey = {};
      function collectOverrides(list) {
        (list || []).forEach(function (m) {
          if (m && m.isOverride === 'Y' && m.periodYear && m.periodMonth) {
            var hv = Math.round((Number(m.value) || 0) * 100) / 100;
            if (isNaN(hv) || hv < 0) hv = 0;
            if (hv > hcCap) hv = hcCap;
            hcByKey[m.periodYear + '-' + m.periodMonth] = {
              py: m.periodYear, pm: m.periodMonth, mi: m.monthIndex || 1, hc: hv
            };
          }
        });
      }
      hcYears.forEach(function (b) { collectOverrides(b.months); });
      collectOverrides(hcView);

      var hcMonths = Object.keys(hcByKey).map(function (k) {
        var o = hcByKey[k];
        return { periodYear: o.py, periodMonth: o.pm, monthIndex: o.mi, headcount: o.hc, isOverride: 'Y' };
      });

      /* Every page-variable read the save needs (the line + hcMonths) is done, so it
         is now safe to dismiss the dialog. The Save button used to close it BEFORE
         this chain ran, letting on-oj-close wipe newRls_headcountYears out from under
         the collection above — close here instead so the bands stay intact while read. */
      $page.variables.addResourceDialogOpen = false;

      var body = {
        lines: [line],
        user:  (context.$application.variables.currentEmail || '')
      };

      try {
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/upsertRlsLines',
          uriParams: { id: estimationId },
          body:      body
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        /* For Capacity and Milestone estimations, sync RC milestone amounts
           to reflect the updated RLS total so estimation and RC revenue stay aligned. */
        var rlsModel = $page.variables.revenueModel || '';
        if (rlsModel === 'Capacity' || rlsModel === 'Milestone') {
          try {
            await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/sync-milestones', {
              method: 'POST', credentials: 'include',
              headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
              body: JSON.stringify({ user: context.$application.variables.currentEmail || 'system' })
            });
          } catch (syncErr) {
            console.warn('[saveRls] milestone sync non-fatal:', syncErr && syncErr.message);
          }
        }

        /* Persist monthly headcount overrides via the dedicated saveRlsMonthly
           endpoint (the original, purpose-built handler → oc_est_rls_monthly).
           Resolve the line id (known on edit; looked up by line_no for a new line). */
        if (hcMonths.length) {
          var hcLineId = isEdit ? (editRow && editRow.line_id) : null;
          if (!hcLineId) {
            try {
              var lr = await Actions.callRest(context, { endpoint: 'oc_estimation/getRlsLines', uriParams: { id: estimationId } });
              if (lr.ok) {
                var found = ((lr.body && lr.body.items) || []).find(function (l) { return Number(l.line_no) === Number(nextLineNo); });
                if (found) { hcLineId = found.line_id; }
              }
            } catch (lrErr) { /* handled below */ }
          }
          if (!hcLineId) {
            await Actions.fireNotificationEvent(context, {
              summary: 'Headcount not saved', message: 'Could not resolve the resource line id.',
              type: 'warning', displayMode: 'transient'
            });
          } else {
            /* Persist through the VBCS service connection (proxied + authenticated),
               NOT a raw cross-origin fetch. The app is served from *.oraclecloud.com
               while ORDS lives on ords-sit.rite.digital: a direct `fetch` POST there
               (a) has no valid session cookie for that origin even with
               credentials:'include', and (b) triggers a CORS preflight that the
               gateway does not answer for this path — so the write was silently
               dropped and the override never reached oc_est_rls_monthly, making the
               dialog revert to the auto headcount on reopen. callRest goes through
               the same channel as upsertRlsLines (which is why line edits persisted
               but the head-count did not). */
            var hcResp = await Actions.callRest(context, {
              endpoint:  'oc_estimation/saveRlsMonthly',
              uriParams: { id: estimationId, line_id: hcLineId },
              body:      { user: (context.$application.variables.currentEmail || 'system'), months: hcMonths }
            });
            if (!hcResp.ok) {
              var hcErrMsg = (hcResp.body && (hcResp.body.error || JSON.stringify(hcResp.body))) || ('HTTP ' + hcResp.status);
              await Actions.fireNotificationEvent(context, {
                summary: 'Headcount save failed (' + hcResp.status + ')', message: hcErrMsg,
                type: 'error', displayMode: 'transient'
              });
            }
          }
        }

        /* Recompute P&L so the KPI cards + Monthly Summary reflect the edit —
           compute_pnl honors is_override='Y'. MUST be a native fetch: the /save
           (saveEstimation) operation is NOT in the callRest design-time catalog, so
           Actions.callRest silently no-ops and compute_pnl never runs — which is why
           the KPI cards stopped refreshing after a save. Every other chain in this app
           recomputes P&L with this same raw fetch to /save. */
        try {
          await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
            method: 'POST', credentials: 'include',
            headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
            body: JSON.stringify({ user: (context.$application.variables.currentEmail || 'system') })
          });
        } catch (pnlErr) { console.warn('[saveRls] PNL recompute non-fatal:', pnlErr && pnlErr.message); }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: isEdit ? 'Resource updated.' : 'Resource added.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        $page.variables.editRlsRow      = null;
        $page.variables.newRls_ovrLineId = null;   // force override reload on next edit
        await Actions.callChain(context, { chain: 'loadRlsChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save resource.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveRlsChain;
});
