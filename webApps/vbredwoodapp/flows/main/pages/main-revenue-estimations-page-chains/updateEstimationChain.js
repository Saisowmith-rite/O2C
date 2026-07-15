/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class updateEstimationChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var id            = $page.variables.editEst_id;
      var opportunity   = $page.variables.editEst_opportunity;
      var opportunityId = $page.variables.editEst_opportunityId;
      var currency      = $page.variables.editEst_currency;
      var contractNumber = $page.variables.editEst_contractNumber;
      var startDate     = $page.variables.editEst_startDate;
      var endDate       = $page.variables.editEst_endDate;
      var transitionEnd = $page.variables.editEst_transitionEndDate;

      if (!id || (!opportunityId && !opportunity) || !currency || !startDate || !endDate) return;

      try {
        /* The ORDS handler reads camelCase keys and only updates fields that are
         * non-null (NVL-coalesced against the existing value). Client and Project #
         * are intentionally not updatable; revenue model is fixed once created. */
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/updateEstimation',
          uriParams: { id: id },
          body: {
            opportunityId:     opportunityId ? Number(opportunityId) : null,
            opportunityName:   opportunity || null,
            currencyCode:      currency || null,
            contractNumber:    contractNumber || null,
            startDate:         startDate || null,
            endDate:           endDate   || null,
            transitionEndDate: transitionEnd || null,
            updatedBy:         $application.variables.currentEmail || $application.variables.userName || ''
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: 'Estimation ' + ($page.variables.editEst_estimationNumber || '') + ' updated.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        /* ── Cascade: postponed project start re-anchors pinned resources ──
         * When the project start date is moved LATER, any resource whose
         * Effective Start Date equalled the OLD project start date is moved
         * forward to the NEW project start date (resources that started on
         * their own later date are left untouched). The upsert MERGE overwrites
         * (does not NVL-coalesce) transition/end dates, client_role_id, etc., so
         * each affected row must be re-sent in full with only effStartDate
         * changed. Non-fatal: a failure here must not undo the saved estimation. */
        var oldStart = ($page.variables.editEst_origStartDate || '').toString().substring(0, 10);
        var newStart = (startDate || '').toString().substring(0, 10);
        if (oldStart && newStart && newStart > oldStart) {
          try {
            var rlsResp = await Actions.callRest(context, {
              endpoint:  'oc_estimation/getRlsLines',
              uriParams: { id: id }
            });
            if (rlsResp.ok) {
              var rbody  = rlsResp.body || {};
              var ritems = Array.isArray(rbody.items) ? rbody.items
                         : (Array.isArray(rbody) ? rbody : []);
              var affected = ritems.filter(function (r) {
                return (r.eff_start_date || '').toString().substring(0, 10) === oldStart;
              });
              if (affected.length) {
                var lines = affected.map(function (r) {
                  return {
                    lineId:              r.line_id,
                    lineNo:              r.line_no,
                    roleId:              r.role_id,
                    roleName:            r.role_name,
                    grade:               r.grade,
                    description:         r.description,
                    clientRoleId:        r.client_role_id,
                    resourceType:        r.resource_type,
                    clientInterview:     r.client_interview,
                    billingStatus:       r.billing_status,
                    countryId:           r.country_id,
                    city:                r.city,
                    resourceCount:       r.resource_count,
                    allocationPct:       r.allocation_pct,
                    billableHrsPerDay:   r.billable_hrs_per_day,
                    utilizationPct:      r.utilization_pct,
                    billRatePerHr:       r.bill_rate_per_hr,
                    corpRatePerHr:       r.corp_rate_per_hr,
                    costRatePerHr:       r.cost_rate_per_hr,
                    contractorCostPerHr: r.contractor_cost_per_hr,
                    effStartDate:        newStart,                       // re-anchored
                    transitionEndDate:   r.transition_end_date || null,
                    effEndDate:          r.eff_end_date || null,
                    rcLaborLineId:       r.rc_labor_line_id
                  };
                });
                var upResp = await Actions.callRest(context, {
                  endpoint:  'oc_estimation/upsertRlsLines',
                  uriParams: { id: id },
                  body: {
                    lines: lines,
                    user:  $application.variables.currentEmail || $application.variables.userName || ''
                  }
                });
                if (upResp.ok) {
                  await Actions.fireNotificationEvent(context, {
                    summary: 'Resources updated',
                    message: affected.length + ' resource start date(s) moved to the new project start date.',
                    type: 'confirmation',
                    displayMode: 'transient'
                  });
                }
              }
            }
          } catch (cascadeErr) {
            console.warn('[updateEstimation] start-date cascade non-fatal:', cascadeErr && cascadeErr.message);
          }
        }

        await Actions.callChain(context, { chain: 'loadEstimationsChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to update estimation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return updateEstimationChain;
});
