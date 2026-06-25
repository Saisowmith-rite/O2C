/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveResourceChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var rec = $page.variables.newResourceRecord || {};
      var fns = $page.functions;

      if (!rec.emp_name || !rec.alloc_start || !rec.alloc_end || !rec.client_role) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Employee Name, Allocation Start/End Date and Client Role are required.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      if (String(rec.alloc_end).substring(0, 10) < String(rec.alloc_start).substring(0, 10)) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Allocation End Date must be on or after the Allocation Start Date.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      var projName = $page.variables.selectedProjectName;
      var raData = $page.variables.RA_DATA;
      var proj = raData[projName];
      if (!proj) return;

      var emp = ($page.variables.EMP_MASTER || {})[rec.emp_name] || {};
      var resources = (proj.resources || []).slice();
      var editId = $page.variables.editingResId;

      var row = {
        res_id: editId || '',
        emp_name: rec.emp_name,
        emp_id: emp.emp_id || rec.emp_id || '',
        org_desig: emp.org_desig || '',
        alloc_start: fns.fmtDate(rec.alloc_start),
        alloc_end: fns.fmtDate(rec.alloc_end),
        billing: rec.billing || 'Billable',
        res_type: rec.res_type || 'Employee',
        country: rec.country || 'India',
        client_role: rec.client_role,
        grade: rec.grade || '',
        corp_cost: rec.corp_cost || '',
        bill_rate: rec.bill_rate || '',
        currency: proj.currency || '',
        hrs_day: rec.hrs_day || 8,
        alloc_pct: (rec.alloc_pct != null ? rec.alloc_pct : 100) + '%'
      };

      if (editId) {
        var idx = resources.findIndex(function (r) { return r.res_id === editId; });
        if (idx >= 0) { row.org_desig = resources[idx].org_desig || row.org_desig; resources[idx] = row; }
      } else {
        var n = $page.variables.resIdCounter || 9;
        row.res_id = 'RES-' + ('00' + n).slice(-3);
        $page.variables.resIdCounter = n + 1;
        resources.push(row);
      }

      proj.resources = resources;
      $page.variables.resourcesADP.data = resources.slice();

      document.getElementById('resourceDialog').close();
      $page.variables.editingResId = null;

      await Actions.fireNotificationEvent(context, {
        summary: 'Success',
        message: editId ? 'Resource updated.' : 'Resource "' + row.emp_name + '" added as ' + row.res_id + '.',
        type: 'confirmation', displayMode: 'transient'
      });
    }
  }

  return saveResourceChain;
});
