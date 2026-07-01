/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Loads the Resource Allocation project list = ALL active projects from
   * Project Master (oc.accrual / getAccrualProjects). Selecting a project opens
   * its resource allocation (main-res-allocation).
   */
  class loadRaListChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      $page.variables.isFetching = true;
      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualProjects'
        });
        if (response.ok) {
          const rows = (response.body.items || []).map(function (r) {
            return {
              project_pk:     r.project_id,
              project_number: r.project_number,
              project_name:   r.project_name,
              client:         r.customer_name,
              opportunity:    r.opportunity_name,
              contract:       r.contract_id,
              currency:       r.currency_code,
              model:          r.revenue_model
            };
          });
          $page.variables.raListADP.data = rows;
          $page.variables.raAllProjects = rows;
        }
      } catch (err) {
        if (err && err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: (err && err.message) || 'Failed to load projects.',
          type: 'error', displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadRaListChain;
});
