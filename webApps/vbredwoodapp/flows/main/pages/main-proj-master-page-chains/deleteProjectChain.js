/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteProjectChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var pid = $page.variables.pendingDeleteProjectId;
      if (!pid) return;

      var name = $page.variables.pendingDeleteProjectName || pid;
      var remaining = ($page.variables.allProjects || []).filter(function (p) {
        return p.project_id !== pid;
      });
      $page.variables.allProjects = remaining;
      $page.variables.projectsADP.data = remaining.slice();

      $page.variables.pendingDeleteProjectId = null;
      $page.variables.pendingDeleteProjectName = '';

      await Actions.fireNotificationEvent(context, {
        summary: 'Deleted',
        message: 'Project "' + name + '" was deleted.',
        type: 'confirmation',
        displayMode: 'transient'
      });
    }
  }

  return deleteProjectChain;
});
