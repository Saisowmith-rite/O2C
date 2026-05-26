/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadUomBillableChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      try {
        var rcId = $page.variables.rateCardId;
        if (!rcId) {
          try {
            var draftStr = sessionStorage.getItem('rcDetailDraft');
            if (draftStr) {
              var draft = JSON.parse(draftStr);
              if (draft.uomBillableEntries && draft.uomBillableEntries.length > 0) {
                $page.variables.uomBillableEntries = draft.uomBillableEntries;
              }
            }
          } catch (e) { /* no-op */ }
          return;
        }

        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/getUomBillableHours',
          uriParams: { id: rcId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var items = (response.body.items || []).map(function(e, idx) {
          return { entryNo: idx + 1, country: e.country, billableHours: e.billable_hours };
        });

        if (items.length === 0) {
          items = [{ entryNo: 1, country: null, billableHours: null }];
        }

        $page.variables.uomBillableEntries  = items;
        $page.variables.uomBillableADP.data = items;

      } catch (err) {
        if (err.name === 'AbortError') return;
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadUomBillableChain;
});
