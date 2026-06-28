/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Loads the Accrual Confirmation List from ORDS (oc.accrual / V_OC_ACCRUAL_LIST)
   * and maps the DB columns onto the row shape the screen already binds to.
   *
   *   DB column            -> UI attribute
   *   project_number       -> project_id   (display + table key)
   *   project_name         -> project_name
   *   customer_name        -> client
   *   opportunity_name     -> opportunity
   *   contract_number      -> contract
   *   currency_code        -> currency
   *   revenue_model        -> model
   *   status               -> status
   *   accrual_id           -> accrual_id   (carried through for the detail page)
   *
   * Setting $page.variables.allAccruals fires buildAccrualFilterOptionsChain
   * via its onValueChanged binding, so the filter dropdowns rebuild from live data.
   */
  class loadAccrualsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccruals'
        });

        if (response.ok) {
          const rows = (response.body.items || []).map(function (r) {
            return {
              project_id:   r.project_number,
              project_name: r.project_name,
              client:       r.customer_name,
              opportunity:  r.opportunity_name,
              contract:     r.contract_number,
              currency:     r.currency_code,
              model:        r.revenue_model,
              status:       r.status,
              accrual_id:   r.accrual_id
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
