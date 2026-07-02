/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';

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

        /* Persist edited monthly headcount OVERRIDES (whole numbers) so they survive
           reload and feed the P&L — compute_pnl uses stored headcount when is_override='Y'.
           Only user-edited months are sent as overrides; untouched months stay auto. */
        try {
          var hcLineId = isEdit ? editRow.line_id : null;
          if (!hcLineId) {
            var lr = await Actions.callRest(context, { endpoint: 'oc_estimation/getRlsLines', uriParams: { id: estimationId } });
            if (lr.ok) {
              var found = ((lr.body && lr.body.items) || []).find(function (l) { return Number(l.line_no) === Number(nextLineNo); });
              if (found) { hcLineId = found.line_id; }
            }
          }
          var hcMonths = [];
          (($page.variables.newRls_headcountYears) || []).forEach(function (b) {
            (b.months || []).forEach(function (m) {
              if (m.isOverride === 'Y' && m.periodYear && m.periodMonth) {
                hcMonths.push({
                  periodYear:  m.periodYear, periodMonth: m.periodMonth,
                  monthIndex:  m.monthIndex || 1,
                  headcount:   Math.round(Number(m.value) || 0), isOverride: 'Y'
                });
              }
            });
          });
          if (hcLineId && hcMonths.length) {
            // RAW fetch (not callRest) so the camelCase body reaches the backend
            // verbatim — VBCS reshapes callRest bodies to the service schema, which
            // was stripping periodYear/periodMonth/isOverride and saving nulls.
            var hcResp = await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/rls/' + hcLineId + '/monthly/save', {
              method: 'POST', credentials: 'include',
              headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
              body: JSON.stringify({ user: (context.$application.variables.currentEmail || 'system'), months: hcMonths })
            });
            if (!hcResp.ok) {
              var hcErrBody = null; try { hcErrBody = await hcResp.json(); } catch (e) {}
              console.warn('[saveRls] monthly HC save HTTP ' + hcResp.status, hcErrBody);
            }
          }
        } catch (hcErr) {
          console.warn('[saveRls] monthly HC override save non-fatal:', hcErr && hcErr.message);
        }

        /* Recompute P&L so the KPI cards (Total Cost / Gross Revenue / Margin) reflect
           the new headcount overrides — compute_pnl honors is_override='Y'. */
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
