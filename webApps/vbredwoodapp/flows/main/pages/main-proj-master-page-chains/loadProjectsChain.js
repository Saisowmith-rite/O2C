/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Loads the Project Master grid from ORDS (oc.accrual / V_OC_PROJECT_HEADER)
   * and maps DB columns onto the row shape the screen already binds to.
   *
   *   project_number   -> project_id   (display + table key, e.g. PRJ-OC-0001)
   *   project_id       -> project_pk   (numeric PK, kept for write-back)
   *   customer_name    -> client
   *   opportunity_name -> opportunity
   *   project_start/end_date -> start_date / end_date
   *   currency_code    -> currency
   *
   * Setting $page.variables.allProjects fires buildProjFilterOptionsChain.
   */
  class loadProjectsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualProjects'
        });

        if (response.ok) {
          const rows = (response.body.items || []).map(function (r) {
            return {
              project_id:     r.project_number,
              project_pk:     r.project_id,
              project_name:   r.project_name,
              client:         r.customer_name,
              opportunity:    r.opportunity_name,
              opportunity_id: r.opportunity_id,
              order_id:       r.order_id,
              contract_id:    r.contract_id,
              revenue_model:  r.revenue_model,
              start_date:     r.project_start_date,
              end_date:       r.project_end_date,
              currency:       r.currency_code
            };
          });
          $page.variables.projectsADP.data = rows;
          $page.variables.allProjects = rows;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to load projects: ' + response.statusText,
            type: 'error', displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load projects.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return loadProjectsChain;
});
