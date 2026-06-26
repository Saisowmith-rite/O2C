/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Deletes a project via ORDS (DELETE projects/:id). Resolves the numeric PK
   * (project_pk) from the displayed row, then reloads the grid.
   */
  class deleteProjectChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var pid = $page.variables.pendingDeleteProjectId;
      if (!pid) return;
      var name = $page.variables.pendingDeleteProjectName || pid;

      var rows = $page.variables.allProjects || [];
      var match = rows.find(function (p) { return p.project_id === pid; });
      var pk = match && match.project_pk;

      $page.variables.pendingDeleteProjectId = null;
      $page.variables.pendingDeleteProjectName = '';

      if (!pk) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Unavailable', message: 'Could not resolve the project to delete.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      try {
        const resp = await Actions.callRest(context, {
          endpoint: 'oc_accrual/deleteProject',
          uriParams: { id: pk }
        });
        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }
        await Actions.fireNotificationEvent(context, {
          summary: 'Deleted', message: 'Project "' + name + '" was deleted.',
          type: 'confirmation', displayMode: 'transient'
        });
        await Actions.callChain(context, { chain: 'loadProjectsChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Delete Failed', message: err.message || 'Failed to delete project.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return deleteProjectChain;
});
