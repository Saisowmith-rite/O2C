/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      var editRow      = $page.variables.editRlsRow;
      var isEdit       = !!(editRow && editRow.rls_id);

      // Build the RLS line object using schema field names
      var line = {
        role_name:               $page.variables.newRls_roleName,
        grade:                   $page.variables.newRls_grade             || null,
        client_role_id:          Number($page.variables.newRls_clientRole) || null,
        resource_type:           $page.variables.newRls_resourceType,
        country_id:              Number($page.variables.newRls_country)   || null,
        billing_status:          $page.variables.newRls_billingStatus,
        eff_start_date:          $page.variables.newRls_effStart          || null,
        eff_end_date:            $page.variables.newRls_effEnd            || null,
        resource_count:          Number($page.variables.newRls_resCount)        || 1,
        corp_rate_per_hr:        Number($page.variables.newRls_corpRate)        || null,
        bill_rate_per_hr:        Number($page.variables.newRls_billRate)        || null,
        contractor_cost_per_hr:  Number($page.variables.newRls_contractorCost)  || null,
        allocation_pct:          Number($page.variables.newRls_allocPct)        || 100,
        billable_hrs_per_day:    Number($page.variables.newRls_billHrsDay)      || 8,
        utilization_pct:         Number($page.variables.newRls_utilizationPct)  || 100
      };
      if (isEdit) { line.line_id = editRow.rls_id; }

      var body = {
        lines: [line],
        user:  (context.$application.variables.currentEmail || '')
      };

      try {
        var response = await Actions.callRest(context, {
          endpoint:  'oc_estimation/upsertRlsLines',
          uriParams: { id: estimationId },
          body:      body
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Saved',
          message: isEdit ? 'Resource updated.' : 'Resource added.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        $page.variables.editRlsRow = null;
        await Actions.callChain(context, { chain: 'loadRlsChain' });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to save resource.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return saveRlsChain;
});
