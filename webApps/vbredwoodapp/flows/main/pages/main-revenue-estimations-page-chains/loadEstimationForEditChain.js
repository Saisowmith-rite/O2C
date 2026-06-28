/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadEstimationForEditChain extends ActionChain {

    async run(context, { estimationId } = {}) {
      const { $page } = context;
      if (!estimationId) return;

      try {
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/getEstimationById',
          uriParams: { id: estimationId }
        });

        // 304 = Not Modified — VB offline-persistence can expose this raw;
        // treat it as success so the cached body is still processed.
        if (!response.ok && response.status !== 304) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var rawBody = response.body || {};
        // ORDS source_type_plsql via HTP.P may deliver the body as a raw string.
        if (typeof rawBody === 'string') {
          try { rawBody = JSON.parse(rawBody); } catch (e) { rawBody = {}; }
        }
        // ORDS may wrap in items[] or return a flat object
        var src = (Array.isArray(rawBody.items) && rawBody.items.length > 0)
          ? rawBody.items[0]
          : rawBody;

        var sd = (src.startDate || src.start_date || '').toString().substring(0, 10);
        var ed = (src.endDate   || src.end_date   || '').toString().substring(0, 10);
        var td = (src.transitionEndDate || src.transition_end_date || src.transition_end || '').toString().substring(0, 10);

        // Prefer detail values; fall back to whatever the row pre-seeded (project
        // number and a few others are not always returned by getEstimationById).
        $page.variables.editEst_id               = src.estimationId     || src.estimation_id     || estimationId;
        $page.variables.editEst_estimationNumber = src.estimationNumber || src.estimation_number || $page.variables.editEst_estimationNumber || '';
        $page.variables.editEst_client           = src.clientName       || src.client_name       || $page.variables.editEst_client || '';
        $page.variables.editEst_model            = src.model            || src.revenue_model      || $page.variables.editEst_model  || '';
        $page.variables.editEst_projectNumber    = src.projectNumber    || src.project_number     || src.projectId || src.project_id || $page.variables.editEst_projectNumber || '';
        $page.variables.editEst_opportunity      = src.opportunityName  || src.opportunity_name   || '';
        // getEstimationById emits opportunityId as a quoted string (e.g. "5") or "".
        // The Opportunity oj-select-single's data provider is keyed by a numeric
        // opportunity_id, and JET matches keys by strict type — so a string id never
        // matches and the dropdown shows its placeholder. Coerce to Number.
        var rawOppId = (src.opportunityId != null && src.opportunityId !== '')
          ? src.opportunityId
          : src.opportunity_id;
        var oppId = (rawOppId == null || rawOppId === '') ? null : Number(rawOppId);
        if (oppId != null && isNaN(oppId)) oppId = null;
        // If the id is missing but we have the name, recover the id from the loaded
        // opportunity LOV so the dropdown still resolves to the right option.
        if (oppId == null && $page.variables.editEst_opportunity) {
          var oppData = ($page.variables.opportunityOptionsForNew && $page.variables.opportunityOptionsForNew.data) || [];
          var match = oppData.find(function (o) { return o.opportunity_name === $page.variables.editEst_opportunity; });
          if (match) oppId = match.opportunity_id;
        }
        $page.variables.editEst_opportunityId    = oppId;
        $page.variables.editEst_currency         = src.currencyCode     || src.currency_code      || null;
        $page.variables.editEst_contractNumber   = src.contractNumber   || src.contract_number    || '';
        $page.variables.editEst_startDate        = sd;
        // Remember the start date as loaded, so updateEstimationChain can detect a
        // postponement and re-anchor resources that were pinned to the old start.
        $page.variables.editEst_origStartDate    = sd;
        $page.variables.editEst_endDate          = ed;
        $page.variables.editEst_transitionEndDate = td;
        // editEst_durationMonths is recomputed reactively by calculateEditDurationChain.

        $page.variables.editEstDialogOpen = true;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: err.message || 'Failed to load estimation for editing.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return loadEstimationForEditChain;
});
