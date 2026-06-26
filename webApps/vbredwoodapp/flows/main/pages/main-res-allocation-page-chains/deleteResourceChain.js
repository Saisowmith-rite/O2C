/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Deletes a resource allocation via ORDS (DELETE resources/:id). The grid row
   * carries alloc_pk (the numeric allocation_id); resolves it from the
   * pending res_id, then reloads the grid from the server.
   */
  class deleteResourceChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rid = $page.variables.pendingDeleteResId;
      if (!rid) return;
      var name = $page.variables.pendingDeleteResName || '';

      var rows = $page.variables.resourcesADP.data || [];
      var match = rows.find(function (r) { return r.res_id === rid; });
      var allocPk = match && match.alloc_pk;

      $page.variables.pendingDeleteResId = null;
      $page.variables.pendingDeleteResName = '';

      if (!allocPk) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Unavailable', message: 'Could not resolve the allocation to delete.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/deleteResource',
          uriParams: { id: allocPk }
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }
        await Actions.fireNotificationEvent(context, {
          summary: 'Removed',
          message: 'Resource ' + (name ? '"' + name + '" ' : '') + 'removed from the project.',
          type: 'confirmation', displayMode: 'transient'
        });
        await Actions.callChain(context, { chain: 'raSelectProjectChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Delete Failed', message: err.message || 'Failed to remove resource.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return deleteResourceChain;
});
