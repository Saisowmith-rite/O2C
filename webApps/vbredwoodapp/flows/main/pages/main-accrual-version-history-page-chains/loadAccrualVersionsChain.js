/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const SYM = { USD: '$', INR: '₹', GBP: '£', EUR: '€' };

  /**
   * vbEnter for the Accrual Version History page. Loads the accrual header
   * (for the code / project / currency) and its version snapshots.
   */
  class loadAccrualVersionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const id = $page.variables.accrualId;
      if (id == null) return;

      $page.variables.isFetching = true;
      let sym = '';

      // 1. Header for the title + currency symbol.
      try {
        const hdrRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualById', uriParams: { id: id }
        });
        if (hdrRes.ok) {
          const h = (hdrRes.body.items || [])[0];
          if (h) {
            $page.variables.vh_accrualNumber = h.accrual_number || '';
            $page.variables.vh_projName = h.project_name || '';
            sym = SYM[h.currency_code] || '';
          }
        }
      } catch (e) { /* title stays default */ }

      function money(n) {
        if (n === null || n === undefined) return '—';
        return sym + Number(n).toLocaleString('en-US');
      }

      // 2. Version snapshots.
      try {
        const verRes = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualVersions',
          uriParams: { id: id },
          queryParams: { nocache: Date.now() }
        });
        if (verRes.ok) {
          $page.variables.historyADP.data = (verRes.body.items || []).map(function (v) {
            return {
              version_id: v.version_id,
              version_no: v.version_no,
              action: v.action,
              status: v.status,
              revenue_disp: money(v.total_calc_revenue),
              resources: v.total_resources,
              action_by: v.action_by,
              action_on_disp: (v.action_on || '').replace('T', ' ').substring(0, 16)
            };
          });
        } else {
          $page.variables.historyADP.data = [];
        }
      } catch (e) {
        if (e.name !== 'AbortError') $page.variables.historyADP.data = [];
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadAccrualVersionsChain;
});
