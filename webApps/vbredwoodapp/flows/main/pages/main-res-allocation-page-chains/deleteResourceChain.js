/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteResourceChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rid = $page.variables.pendingDeleteResId;
      if (!rid) return;

      var name = $page.variables.pendingDeleteResName || '';
      var proj = $page.variables.RA_DATA[$page.variables.selectedProjectName];
      if (!proj) return;

      proj.resources = (proj.resources || []).filter(function (r) { return r.res_id !== rid; });
      $page.variables.resourcesADP.data = proj.resources.slice();

      $page.variables.pendingDeleteResId = null;
      $page.variables.pendingDeleteResName = '';

      await Actions.fireNotificationEvent(context, {
        summary: 'Removed',
        message: 'Resource ' + (name ? '"' + name + '" ' : '') + 'removed from the project.',
        type: 'confirmation', displayMode: 'transient'
      });
    }
  }

  return deleteResourceChain;
});
