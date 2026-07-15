/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class createEstimationChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var client          = $page.variables.newEst_client;
      var opportunity     = $page.variables.newEst_opportunity;
      var opportunityId   = $page.variables.newEst_opportunityId;
      var rateCardId      = $page.variables.newEst_rateCardId;
      var model           = $page.variables.newEst_model;
      var currency        = $page.variables.newEst_currency;
      var startDate       = $page.variables.newEst_startDate;
      var endDate         = $page.variables.newEst_endDate;
      var contractNumber  = $page.variables.newEst_contractNumber;
      var projectNumber   = $page.variables.newEst_projectNumber;
      var transitionEnd   = $page.variables.newEst_transitionEndDate;
      var duration        = $page.variables.newEst_durationMonths;

      if (!client || (!opportunityId && !opportunity) || !model || !currency || !startDate || !endDate) return;

      var d10 = function(v) { return v ? String(v).substring(0, 10) : null; };

      // Estimation dates must fall within the selected opportunity's date range.
      // Only an EXISTING opportunity is checked — a typed (new) opportunity adopts
      // these very dates as its own start/end below, so it is always in range.
      var selectedOpp = (($page.variables.opportunityOptionsForNew
                          && $page.variables.opportunityOptionsForNew.data) || [])
                        .find(function(o) { return o.opportunity_name === opportunity; });
      if (selectedOpp) {
        var oppS = d10(selectedOpp.opportunity_start_date);
        var oppE = d10(selectedOpp.opportunity_end_date);
        var estS = d10(startDate);
        var estE = d10(endDate);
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

      try {
        // If opportunity was typed (not selected from list) — create it first
        if (!opportunityId && opportunity && opportunity.trim()) {
          var clientRecord = ($page.variables.masterCustomersRaw || []).find(function(c) {
            return c.customer_name === client;
          });
          if (!clientRecord || !clientRecord.customer_id) {
            await Actions.fireNotificationEvent(context, {
              summary: 'Validation',
              message: 'Please select a valid Client before saving.',
              type: 'warning',
              displayMode: 'transient'
            });
            return;
          }
          // Persist the Project Start / End dates as the new opportunity's own
          // effective start / end dates (YYYY-MM-DD), so a typed opportunity is
          // created complete — matching the Opportunity Master create flow.
          var oppCreateResp = await Actions.callRest(context, {
            endpoint: 'oc_masters/createOpportunity',
            body: {
              opportunityName: opportunity.trim(),
              clientId: Number(clientRecord.customer_id),
              status: 'Open',
              opportunityStartDate: d10(startDate),
              opportunityEndDate:   d10(endDate),
              createdBy: $application.variables.currentEmail || $application.variables.userName || ''
            }
          });
          var oppBody = oppCreateResp.body;
          if (typeof oppBody === 'string') { try { oppBody = JSON.parse(oppBody); } catch(e) { oppBody = {}; } }
          oppBody = oppBody || {};
          if (!oppCreateResp.ok) {
            throw new Error(oppBody.error || 'Failed to create opportunity.');
          }
          opportunityId = oppBody.opportunityId;
          $page.variables.newEst_opportunityId = opportunityId;
          // Refresh opportunities LOV in background
          Actions.callRest(context, { endpoint: 'oc_lov/lovOpportunities' }).then(function(r) {
            if (r.ok) $page.variables.opportunityOptionsForNew.data = r.body.items || [];
          });
        }

        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/createEstimation',
          body: {
            client_name:         client,
            opportunity_name:    opportunity,
            opportunity_id:      opportunityId ? Number(opportunityId) : null,
            rateCardId:          rateCardId    ? Number(rateCardId)    : null,
            revenue_model:       model,
            currency_code:       currency,
            contract_number:     contractNumber || null,
            project_number:      projectNumber  || null,
            start_date:          startDate      || null,
            end_date:            endDate        || null,
            transition_end_date: transitionEnd  || null,
            duration_months:     duration       ? Number(duration) : null,
            created_by:          $application.variables.currentEmail || $application.variables.userName || ''
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var respBody = response.body || {};
        if (typeof respBody === 'string') { try { respBody = JSON.parse(respBody); } catch(e) { respBody = {}; } }
        var newId = respBody.estimationId || respBody.estimation_id;

        /* Reset all new-estimation form fields */
        $page.variables.newEst_client            = '';
        $page.variables.newEst_oppMode           = 'select';
        $page.variables.newEst_hasRateCard       = false;
        $page.variables.newEst_opportunity       = '';
        $page.variables.newEst_opportunityId     = null;
        $page.variables.newEst_rateCardId        = null;
        $page.variables.newEst_model             = null;
        $page.variables.newEst_currency          = null;
        $page.variables.newEst_contractNumber    = '';
        $page.variables.newEst_projectNumber     = '';
        $page.variables.newEst_startDate         = '';
        $page.variables.newEst_endDate           = '';
        $page.variables.newEst_transitionEndDate = '';
        $page.variables.newEst_durationMonths    = '';

        if (newId) {
          await Actions.navigateToPage(context, {
            page: 'main-revenue-estimation-detail',
            params: { estimationId: newId }
          });
        } else {
          await Actions.callChain(context, { chain: 'loadEstimationsChain' });
        }

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to create estimation.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return createEstimationChain;
});
