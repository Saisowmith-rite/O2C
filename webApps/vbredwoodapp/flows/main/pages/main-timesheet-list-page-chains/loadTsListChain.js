/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Loads the Timesheet project list = ALL active projects from Project Master
   * (oc.accrual / getAccrualProjects -> v_oc_project_header) — the same source
   * as the Accrual Confirmation list. Selecting a project opens its monthly
   * timesheet (main-accrual-timesheet).
   */
  class loadTsListChain extends ActionChain {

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
          $page.variables.tsListADP.data = rows;
          $page.variables.tsAllProjects = rows;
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

  return loadTsListChain;
});
