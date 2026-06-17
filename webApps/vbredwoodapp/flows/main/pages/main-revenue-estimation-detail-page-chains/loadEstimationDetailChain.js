/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions', 'vb/ArrayDataProvider2'],
       (ActionChain, Actions, ArrayDataProvider2) => {
  'use strict';

  class loadEstimationDetailChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_estimation/getEstimationById',
          uriParams: { id: estimationId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var rawBody = response.body || {};
        // ORDS may wrap in items[] or return flat object
        var src = (Array.isArray(rawBody.items) && rawBody.items.length > 0)
          ? rawBody.items[0]
          : rawBody;

        // ORDS detail handler returns camelCase; normalize to snake_case for page bindings.
        // P&L totals are nested under pnlTotals{}.
        var pnl = src.pnlTotals || {};
        var grev = pnl.grossRevenue || src.gross_revenue || 0;
        var tcost = pnl.totalDirectCost || src.total_cost || 0;
        var gm   = pnl.grossMargin != null ? pnl.grossMargin
                   : (src.gross_margin != null ? src.gross_margin : (grev - tcost));
        var gmPct = src.gross_margin_pct != null ? src.gross_margin_pct
                    : (pnl.grossRevenue > 0 ? (gm / grev * 100) : 0);

        // Duration in months from start/end dates
        var sd = src.startDate || src.start_date || '';
        var ed = src.endDate   || src.end_date   || '';
        var durMonths = src.durationMonths || src.duration_months || null;
        if (!durMonths && sd && ed) {
          var d1 = new Date(sd), d2 = new Date(ed);
          durMonths = (d2.getFullYear() - d1.getFullYear()) * 12 + (d2.getMonth() - d1.getMonth());
          if (durMonths < 0) durMonths = 0;
        }

        var est = {
          estimation_id:       src.estimationId      || src.estimation_id,
          estimation_number:   src.estimationNumber  || src.estimation_number  || '',
          client_name:         src.clientName        || src.client_name        || '',
          opportunity_name:    src.opportunityName   || src.opportunity_name   || '',
          revenue_model:       src.model             || src.revenue_model      || '',
          currency_code:       src.currencyCode      || src.currency_code      || '',
          contract_number:     src.contractNumber    || src.contract_number    || '',
          project_number:      src.projectNumber     || src.project_number     || src.projectId || src.project_id || '',
          start_date:          sd,
          end_date:            ed,
          transition_end_date: src.transitionEndDate || src.transition_end_date || src.transition_end || null,
          duration_months:     durMonths,
          version_no:          src.versionNo         || src.version_no         || '',
          status:              src.status            || '',
          created_by:          src.createdBy         || src.created_by         || '',
          created_on:          src.createdOn         || src.created_on         || '',
          total_cost:          tcost,
          gross_revenue:       grev,
          gross_margin:        gm,
          gross_margin_pct:    gmPct
        };
        $page.variables.estimation = est;

        var rlsItems = Array.isArray(est.rls) ? est.rls : [];
        $page.variables.rlsADP.data  = rlsItems;
        $page.variables.rlsCount     = rlsItems.length;

        var otherItems = Array.isArray(est.other_costs) ? est.other_costs : [];
        $page.variables.otherCostsADP.data = otherItems;
        $page.variables.otherCostCount     = otherItems.length;

        var volItems = Array.isArray(est.volume_lines) ? est.volume_lines : [];
        $page.variables.volumeLinesADP.data = volItems;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Load Error',
          message: err.message || 'Failed to load estimation details.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadEstimationDetailChain;
});
