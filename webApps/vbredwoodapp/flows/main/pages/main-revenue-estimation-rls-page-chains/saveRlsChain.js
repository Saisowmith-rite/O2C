/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveRlsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      var editRow      = $page.variables.editRlsRow;
      var isEdit       = !!(editRow && editRow.line_id);

      /* Build line using camelCase keys — matches backend JSON_TABLE PATH definitions */
      var line = {
        roleName:            $page.variables.newRls_roleName                      || null,
        roleId:              Number($page.variables.newRls_clientRole)            || null,
        grade:               $page.variables.newRls_grade                         || null,
        resourceType:        $page.variables.newRls_resourceType                  || null,
        billingStatus:       $page.variables.newRls_billingStatus                 || null,
        countryId:           Number($page.variables.newRls_country)               || null,
        resourceCount:       Number($page.variables.newRls_resCount)              || 1,
        allocationPct:       Number($page.variables.newRls_allocPct)              || 100,
        billableHrsPerDay:   Number($page.variables.newRls_billHrsDay)            || 8,
        utilizationPct:      Number($page.variables.newRls_utilizationPct)        || 100,
        billRatePerHr:       Number($page.variables.newRls_billRate)              || null,
        corpRatePerHr:       Number($page.variables.newRls_corpRate)              || null,
        contractorCostPerHr: Number($page.variables.newRls_contractorCost)        || null,
        effStartDate:        $page.variables.newRls_effStart                      || null,
        transitionEndDate:   $page.variables.newRls_transEnd                      || null,
        effEndDate:          $page.variables.newRls_effEnd                        || null
      };

      /* For edit: send lineNo so MERGE key matches existing row */
      if (isEdit) { line.lineNo = editRow.line_no; }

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
