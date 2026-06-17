/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      var editRow      = $page.variables.editRlsRow;
      var isEdit       = !!(editRow && editRow.rls_id);

      var body = {
        estimation_id:      estimationId,
        role_name:          $page.variables.newRls_roleName,
        grade:              $page.variables.newRls_grade          || null,
        description:        $page.variables.newRls_description    || null,
        resource_type:      $page.variables.newRls_resourceType,
        country:            $page.variables.newRls_country        || null,
        city:               $page.variables.newRls_city           || null,
        billing_status:     $page.variables.newRls_billingStatus,
        client_role:        $page.variables.newRls_clientRole     || null,
        eff_start:          $page.variables.newRls_effStart       || null,
        trans_end:          $page.variables.newRls_transEnd       || null,
        eff_end:            $page.variables.newRls_effEnd         || null,
        res_count:          Number($page.variables.newRls_resCount)       || 1,
        corp_rate_hr:       Number($page.variables.newRls_corpRate)       || null,
        bill_rate_hr:       Number($page.variables.newRls_billRate)       || null,
        contractor_cost_hr: Number($page.variables.newRls_contractorCost) || null,
        alloc_pct:          Number($page.variables.newRls_allocPct)       || 100,
        bill_hrs_day:       Number($page.variables.newRls_billHrsDay)     || 8,
        utilization_pct:    Number($page.variables.newRls_utilizationPct) || 100,
        client_interview:   $page.variables.newRls_clientInterview || null
      };

      try {
        var endpoint = isEdit ? 'oc_estimation/updateRlsResource' : 'oc_estimation/addRlsResource';
        var uriParams = isEdit ? { id: editRow.rls_id } : {};

        var response = await Actions.callRest(context, { endpoint, uriParams, body });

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
