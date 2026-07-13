/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class handleWorkflowActionChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
      const action       = $page.variables.workflowAction;
      const estimationId = $page.variables.estimationId;
      if (!action || !estimationId) return;

      var actor = $application.variables.currentEmail || $application.variables.userName || 'system';

      // ── Project dates within the Opportunity date range (saveDraft + submit) ─
      // The estimation's project period must stay within the opportunity's own
      // start/end dates. Enforced whenever the estimation is persisted. The range
      // is loaded in loadEstimationDetailChain; blank (older opportunities with no
      // dates) means no constraint. YYYY-MM-DD strings compare chronologically.
      if (action === 'saveDraft' || action === 'submit') {
        var d10  = function(v) { return v ? String(v).substring(0, 10) : ''; };
        var oppS = d10($page.variables.estOppStartDate);
        var oppE = d10($page.variables.estOppEndDate);
        var estS = d10($page.variables.estStartDate);
        var estE = d10($page.variables.estEndDate);
        if ((oppS && estS && estS < oppS) || (oppE && estE && estE > oppE)) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Dates Outside Opportunity Range',
            message: 'Project dates must fall within the opportunity period (' +
                     (oppS || '—') + ' to ' + (oppE || '—') + ').',
            type: 'error', displayMode: 'transient'
          });
          return;
        }
      }

      // ── Revenue alignment gate (SUBMIT only) ──────────────────────────────
      // Block submission if the estimation's gross revenue does not match the
      // linked Rate Card's estimated_revenue. The user must update the Rate Card
      // (adjust milestone amounts or the estimated_revenue field) before submitting.
      // NOT enforced on Save Draft — a draft may be saved (e.g. after editing the
      // project dates) while revenue is still being aligned.
      if (action === 'submit') {
        var rcId    = $page.variables.estRateCardId;
        var model   = $page.variables.estRevenueModel || '';
        var modelsToCheck = ['Labor / T&M', 'Capacity', 'Milestone'];
        if (rcId && modelsToCheck.indexOf(model) >= 0) {
          try {
            var rcCheckResp = await Actions.callRest(context, {
              endpoint:  'oc_ratecard/getRateCardById',
              uriParams: { id: rcId }
            });
            if (rcCheckResp.ok && rcCheckResp.body) {
              var rcEstRev = Number(rcCheckResp.body.estimatedRevenue || 0);
              var grossRev = Number($page.variables.estGrossRevenue   || 0);
              if (Math.abs(grossRev - rcEstRev) > 0.01) {
                var fmt = function(n) {
                  return (n || 0).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
                };
                await Actions.fireNotificationEvent(context, {
                  summary: 'Revenue Mismatch — Cannot Submit',
                  message: 'Estimation gross revenue (' + fmt(grossRev) + ') does not match the Rate Card estimated revenue (' + fmt(rcEstRev) + '). ' +
                           'Update the Rate Card to match before submitting.',
                  type: 'error', displayMode: 'transient'
                });
                return;
              }
            }
          } catch (mismatchErr) {
            console.warn('[handleWorkflowActionChain] RC mismatch check non-fatal:', mismatchErr && mismatchErr.message);
          }
        }
      }

      // ── Volume model: Resource Revenue vs Volume Revenue alignment gate ─────
      // (SUBMIT only — a Volume draft may be saved while the two revenue figures
      // are still being aligned, e.g. after a project-date edit.)
      // labor_revenue (RLS bill-rate revenue) must equal volume_revenue (volume-
      // line revenue) within REVENUE_TOLERANCE. Floating-point rounding across
      // monthly volumes and rates can produce sub-unit drift — 1.0 covers that
      // without hiding real mismatches.
      if (action === 'submit') {
        var volModel = $page.variables.estRevenueModel || '';
        if (volModel === 'Volume') {
          try {
            var REVENUE_TOLERANCE = 2.0;
            var volPnlResp = await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/pnl', {
              credentials: 'include', headers: { 'Accept': 'application/json' }
            });
            if (volPnlResp.ok) {
              var volPnlJson = await volPnlResp.json();
              var volPnlRows = Array.isArray(volPnlJson.items) ? volPnlJson.items : [];
              var totalLaborRev  = 0, totalVolumeRev = 0;
              volPnlRows.forEach(function(r) {
                totalLaborRev  += (r.labor_revenue  != null ? Number(r.labor_revenue)  : 0);
                totalVolumeRev += (r.volume_revenue != null ? Number(r.volume_revenue) : 0);
              });
              totalLaborRev  = Math.round(totalLaborRev  * 100) / 100;
              totalVolumeRev = Math.round(totalVolumeRev * 100) / 100;
              if ((totalLaborRev > 0 || totalVolumeRev > 0) &&
                  Math.abs(totalLaborRev - totalVolumeRev) > REVENUE_TOLERANCE) {
                var fmtVol = function(n) {
                  return (n || 0).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
                };
                await Actions.fireNotificationEvent(context, {
                  summary: 'Revenue Mismatch — Cannot Submit',
                  message: 'Resource Revenue (' + fmtVol(totalLaborRev) + ') does not match Volume Revenue (' +
                           fmtVol(totalVolumeRev) + '). ' +
                           'Align resource bill rates or volume line rates before submitting.',
                  type: 'error', displayMode: 'transient'
                });
                return;
              }
            }
          } catch (volMismatchErr) {
            console.warn('[handleWorkflowActionChain] Volume revenue check non-fatal:', volMismatchErr && volMismatchErr.message);
          }
        }
      }

      // ── Adjusted revenue target gate (submit only) ────────────────────────
      // If the user saved an adjusted revenue target, gross revenue must equal
      // it before submission. Blocks when the user chose "manual" but hasn't
      // yet adjusted bill rates to reach the target.
      // ADJ_REVENUE_TOLERANCE mirrors the Volume Labor-vs-Volume gate above:
      // the discount-% round-trip (target -> discountPct rounded to 3dp ->
      // rates rounded to 4dp -> per-month/per-line revenue rounded to 2dp,
      // summed across every RLS line and month) produces a few dollars of
      // unavoidable float drift on larger estimations — 0.01 flags that as a
      // real mismatch when it isn't.
      if (action === 'submit') {
        try {
          var ADJ_REVENUE_TOLERANCE = 2.0;
          var adjResp = await Actions.callRest(context, {
            endpoint:  'oc_estimation/getAdjustRevenue',
            uriParams: { id: estimationId }
          });
          if (adjResp && adjResp.ok && adjResp.body) {
            var adjBody = adjResp.body || {};
            if (typeof adjBody === 'string') { try { adjBody = JSON.parse(adjBody); } catch (e) { adjBody = {}; } }
            var adjRow = (Array.isArray(adjBody.items) && adjBody.items.length) ? adjBody.items[0] : adjBody;
            if (adjRow && adjRow.adjusted_revenue != null) {
              var adjRev   = Number(adjRow.adjusted_revenue);
              var grossRev = Number($page.variables.estGrossRevenue || 0);
              if (Math.abs(adjRev - grossRev) > ADJ_REVENUE_TOLERANCE) {
                var fmtAdj = function(n) {
                  return (n || 0).toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
                };
                await Actions.fireNotificationEvent(context, {
                  summary: 'Revenue Adjustment Incomplete',
                  message: 'Adjusted revenue target (' + fmtAdj(adjRev) + ') does not match current gross revenue (' +
                           fmtAdj(grossRev) + '). Apply the uniform discount or adjust bill rates manually to ' +
                           'match the target before submitting.',
                  type: 'error', displayMode: 'transient'
                });
                return;
              }
            }
          }
        } catch (adjErr) {
          console.warn('[handleWorkflowActionChain] adjusted revenue check non-fatal:', adjErr && adjErr.message);
        }
      }

      // ── Save Draft ────────────────────────────────────────────────────────
      // Persists the editable header fields (project Start/End/Transition dates)
      // via updateEstimation, then recomputes PNL and reloads. Duration is derived
      // from Start/End on reload (getEstimationById returns no stored duration).
      if (action === 'saveDraft') {
        try {
          var saveResp = await Actions.callRest(context, {
            endpoint:  'oc_estimation/updateEstimation',
            uriParams: { id: estimationId },
            body: {
              opportunityName:   $page.variables.estOpportunityName   || '',
              currencyCode:      $page.variables.estCurrencyCode      || '',
              contractNumber:    $page.variables.estContractNumber    || '',
              startDate:         $page.variables.estStartDate         || '',
              endDate:           $page.variables.estEndDate           || '',
              transitionEndDate: $page.variables.estTransitionEndDate || '',
              updatedBy:         actor
            }
          });
          if (!saveResp.ok) {
            throw new Error((saveResp.body && saveResp.body.error) || 'HTTP ' + saveResp.status);
          }
          /* Trigger PNL recompute so KPIs (Gross Revenue, Total Cost, Gross Margin)
             reflect the latest RLS lines and RC milestones after the header save. */
          try {
            await fetch(ORDS_BASE + '/oc/estimations/' + estimationId + '/save', {
              method: 'POST', credentials: 'include',
              headers: { 'Content-Type': 'application/json', 'Accept': 'application/json' },
              body: JSON.stringify({ actor: actor, comments: 'Save Draft' })
            });
          } catch (pnlErr) {
            console.warn('[saveDraft] PNL recompute non-fatal:', pnlErr && pnlErr.message);
          }
          await Actions.fireNotificationEvent(context, {
            summary: 'Saved',
            message: 'Estimation saved as draft.',
            type: 'confirmation',
            displayMode: 'transient'
          });
          await Actions.callChain(context, { chain: 'loadEstimationDetailChain' });
        } catch (err) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Save Failed',
            message: err.message || 'Could not save draft.',
            type: 'error',
            displayMode: 'transient'
          });
        }
        return;
      }

      // ── Copy ─────────────────────────────────────────────────────────────
      if (action === 'copy') {
        try {
          // Pass the (possibly changed) revenue model. The server keeps the source
          // model when newModel is null/equal, and rejects a change when a contract
          // is tied to the estimation.
          var copyResp = await Actions.callRest(context, {
            endpoint:  'oc_estimation/copyEstimation',
            uriParams: { id: estimationId },
            body: {
              user:     actor,
              newModel: $page.variables.copyNewModel || null
            }
          });
          if (!copyResp.ok) {
            throw new Error((copyResp.body && copyResp.body.error) || 'HTTP ' + copyResp.status);
          }
          // The copy keeps the same estimation NUMBER; only version_no differs.
          // Open the new (latest, editable) version so the user is not left on the
          // now-superseded source. newEstimationId is the new version's row id.
          var newId = copyResp.body && copyResp.body.newEstimationId;
          await Actions.fireNotificationEvent(context, {
            summary: 'Copied',
            message: 'New draft version created.',
            type: 'confirmation',
            displayMode: 'transient'
          });
          if (newId) {
            await Actions.navigateToPage(context, {
              page: 'main-revenue-estimation-detail',
              params: { estimationId: newId }
            });
          } else {
            await Actions.callChain(context, { chain: 'loadEstimationDetailChain' });
          }
        } catch (err) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Copy Failed',
            message: err.message || 'Could not copy estimation.',
            type: 'error',
            displayMode: 'transient'
          });
        }
        return;
      }

      // ── Workflow state transitions ─────────────────────────────────────────
      var endpointMap = {
        'submit':    'oc_estimation/submitEstimation',
        'approveL1': 'oc_estimation/approveL1Estimation',
        'approveL2': 'oc_estimation/approveL2Estimation',
        'reject':    'oc_estimation/rejectEstimation'
      };

      var endpoint = endpointMap[action];
      if (!endpoint) return;

      var body = {
        actor:    actor,
        comments: action === 'reject' ? ($page.variables.rejectComments || '') : ''
      };

      try {
        var response = await Actions.callRest(context, {
          endpoint:  endpoint,
          uriParams: { id: estimationId },
          body:      body
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var msgMap = {
          'submit':    'Estimation submitted for L1 approval.',
          'approveL1': 'L1 approval granted.',
          'approveL2': 'Final approval granted.',
          'reject':    'Estimation rejected.'
        };

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: msgMap[action] || 'Action completed.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.callChain(context, { chain: 'loadEstimationDetailChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Action failed.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return handleWorkflowActionChain;
});
