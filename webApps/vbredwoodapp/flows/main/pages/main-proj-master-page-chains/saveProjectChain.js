/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveProjectChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rec = $page.variables.newProjectRecord || {};

      if (!rec.client || !rec.opportunity || !rec.contract_id || !rec.project_name || !rec.start_date || !rec.end_date) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Client, Opportunity, Contract ID, Project Name, Start Date and End Date are required.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }
      if (String(rec.end_date).substring(0, 10) < String(rec.start_date).substring(0, 10)) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Project End Date must be on or after the Project Start Date.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      var all = ($page.variables.allProjects || []).slice();
      var editId = $page.variables.editingProjectId;

      var row = {
        client: rec.client,
        opportunity: rec.opportunity,
        opportunity_id: rec.opportunity_id || '',
        order_id: rec.order_id || '',
        contract_id: rec.contract_id,
        project_name: rec.project_name,
        revenue_model: rec.revenue_model || 'T&M',
        start_date: String(rec.start_date).substring(0, 10),
        end_date: String(rec.end_date).substring(0, 10),
        currency: rec.currency || 'USD'
      };

      if (editId) {
        row.project_id = editId;
        var idx = all.findIndex(function (p) { return p.project_id === editId; });
        if (idx >= 0) {
          row.opportunity_id = all[idx].opportunity_id || row.opportunity_id;
          row.order_id = all[idx].order_id || row.order_id;
          all[idx] = row;
        }
      } else {
        var n = $page.variables.projIdCounter || 4;
        row.project_id = 'PRJ-2026-' + ('00' + n).slice(-3);
        row.order_id = 'ORD-' + (10044 + n);
        row.opportunity_id = row.opportunity_id || ('OPP-2026-' + ('00' + n).slice(-3));
        $page.variables.projIdCounter = n + 1;
        all.push(row);
      }

      $page.variables.allProjects = all;
      document.getElementById('projectDialog').close();

      await Actions.callChain(context, { chain: 'applyProjFilterChain' });

      await Actions.fireNotificationEvent(context, {
        summary: 'Success',
        message: editId
          ? 'Project "' + row.project_name + '" updated successfully.'
          : 'Project "' + row.project_name + '" created as ' + row.project_id + '.',
        type: 'confirmation',
        displayMode: 'transient'
      });

      $page.variables.editingProjectId = null;
    }
  }

  return saveProjectChain;
});
