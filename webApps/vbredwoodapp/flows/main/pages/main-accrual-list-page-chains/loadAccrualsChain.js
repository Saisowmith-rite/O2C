/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Loads the Accrual Confirmation List = ALL active projects from Project Master
   * (oc.accrual / getAccrualProjects -> v_oc_project_header). Selecting a project
   * opens its per-project accruals screen (Create Accrual + that project's
   * accruals). DB columns are mapped onto the row shape the table binds to.
   *
   *   DB column         -> UI attribute
   *   project_id        -> project_pk   (numeric PK; table key + navigation)
   *   project_number    -> project_number (display)
   *   project_name      -> project_name
   *   customer_name     -> client
   *   opportunity_name  -> opportunity
   *   contract_id       -> contract
   *   currency_code     -> currency
   *   revenue_model     -> model
   *
   * Setting $page.variables.allAccruals fires buildAccrualFilterOptionsChain
   * via its onValueChanged binding, so the filter dropdowns rebuild from live data.
   */
  class loadAccrualsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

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
          $page.variables.accrualsADP.data = rows;
          // Assigning allAccruals triggers buildAccrualFilterOptionsChain.
          $page.variables.allAccruals = rows;
        } else {
          await Actions.fireNotificationEvent(context, {
            summary: 'Error',
            message: 'Failed to load accruals: ' + response.statusText,
            type: 'error', displayMode: 'transient'
          });
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load accruals.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return loadAccrualsChain;
});
