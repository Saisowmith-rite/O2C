/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * "Get Resources" — pulls the selected project's resource allocations from
   * RitePulse and imports them into oc_resource_allocation. The import endpoint
   * resolves country_id, corp_cost_per_hr (corp rate master) and bill_rate_per_hr
   * (project rate card) from the O2C masters; org_designation = role_name.
   *
   *   RitePulse: GET /api/revenue/multiple?filter=resource_allocation_line_item&project_code=<code>
   *   Import:    POST /oc/accrual/projects/<projPk>/resources/import   (one per resource)
   *
   * Projects are matched across systems by PROJECT CODE (oc_project.project_number,
   * e.g. PRJ-2026-1002), which is identical in RitePulse and O2C. The O2C import
   * endpoint still needs the numeric PK (ra_projPk) for its inserts.
   *
   * CORS: this calls RitePulse directly from the browser; RitePulse must allow the
   * VBCS app origin. If it doesn't, the fetch fails (handled below). A server-side
   * alternative (ORDS UTL_HTTP/APEX_WEB_SERVICE) is documented in
   * docs/ritepulse_resource_sync_mapping.md.
   */
  class getResourcesChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;
      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_uat';
      var RP_BASE   = 'https://ritepulse-dev.rite.digital/api/revenue/multiple';
      var actor = ($application && $application.variables && $application.variables.currentEmail) || 'RITEPULSE';

      var projPk   = $page.variables.ra_projPk;   // numeric PK — for the O2C import endpoint
      var projCode = $page.variables.ra_projId;    // project code (PRJ-…) — the cross-system key
      if (!$page.variables.selectedProjectName || !projPk || !projCode) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Project required',
          message: 'Please select a Project Name before getting resources.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }

      try {
        var rpUrl = RP_BASE + '?filter=resource_allocation_line_item&project_code=' + encodeURIComponent(projCode);
        var rpResp = await fetch(rpUrl, { method: 'GET', headers: { 'Accept': 'application/json' } });
        if (rpResp.status === 404) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Project not found',
            message: 'Project details not found in your Project Management System.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }
        if (!rpResp.ok) throw new Error('RitePulse HTTP ' + rpResp.status);
        var rows = await rpResp.json();
        if (!Array.isArray(rows) || rows.length === 0) {
          await Actions.fireNotificationEvent(context, {
            summary: 'No resources', message: 'RitePulse returned no resources for this project.',
            type: 'warning', displayMode: 'transient'
          });
          return;
        }

        var ok = 0, fail = 0;
        for (var i = 0; i < rows.length; i++) {
          var r = rows[i];
          var body = {
            employeeName:      r.employee_name,
            employeeId:        r.employee_id,
            roleName:          r.role_name,
            clientRole:        r.client_role,
            grade:             r.grade,
            skill:             r.skill,
            country:           r.country,
            currency:          r.rate_card_currency,
            billingStatus:     r.billing_status,
            resourceType:      r.resource_type,
            allocationStart:   r.allocation_start_date,
            allocationEnd:     r.allocation_end_date,
            billableHrsPerDay: r.billable_hours_per_day,
            allocationPct:     r.allocation_pct,
            corpCostApi:       r.corporate_cost_per_hr,
            createdBy:         actor
          };
          try {
            var impResp = await fetch(ORDS_BASE + '/oc/accrual/projects/' + projPk + '/resources/import', {
              method: 'POST',
              headers: { 'Content-Type': 'application/json' },
              body: JSON.stringify(body)
            });
            if (impResp.ok) { ok++; } else { fail++; }
          } catch (e) { fail++; }
        }

        // Refresh the grid from the DB.
        await Actions.callChain(context, { chain: 'raSelectProjectChain' });

        await Actions.fireNotificationEvent(context, {
          summary: 'Get Resources',
          message: 'Imported ' + ok + ' resource(s)' + (fail ? ', ' + fail + ' failed.' : '.'),
          type: fail ? 'warning' : 'confirmation', displayMode: 'transient'
        });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Get Resources failed',
          message: err.message || 'Could not fetch resources from RitePulse.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return getResourcesChain;
});
