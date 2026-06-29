/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Populates the project header fields from the live lookup map and loads
   * that project's resource allocations from ORDS (oc.accrual / V_OC_RESOURCE_ALLOCATION).
   * DB columns are mapped onto the resourceType the grid already binds to.
   */
  class raSelectProjectChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var name = $page.variables.selectedProjectName;
      var p = ($page.variables.raProjectsMap || {})[name];

      if (!p) {
        $page.variables.ra_projId = '';
        $page.variables.ra_projPk = null;
        $page.variables.ra_client = '';
        $page.variables.ra_opp = '';
        $page.variables.ra_oppId = '';
        $page.variables.ra_model = '';
        $page.variables.ra_start = '';
        $page.variables.ra_end = '';
        $page.variables.resourcesADP.data = [];
        $page.variables.roleOptionsADP.data = [];
        return;
      }

      $page.variables.ra_projId = p.id;
      $page.variables.ra_projPk = p.projPk;
      $page.variables.ra_client = p.client;
      $page.variables.ra_opp = p.opp;
      $page.variables.ra_oppId = p.oppCode || '';
      $page.variables.ra_model = p.model;
      $page.variables.ra_start = p.start;
      $page.variables.ra_end = p.end;

      // Blank the grid immediately; it repopulates only if this project has data.
      $page.variables.resourcesADP.data = [];

      try {
        const calls = [
          Actions.callRest(context, {
            endpoint: 'oc_accrual/getProjectResources',
            uriParams: { id: p.projPk },
            queryParams: { nocache: Date.now() }
          }),
          // Corporate Rate Master — source for the auto-populated Corp Cost/hr.
          Actions.callRest(context, { endpoint: 'oc_corp_master/listCorpRates' })
        ];
        if (p.rcId) {
          calls.push(Actions.callRest(context, {
            endpoint: 'oc_ratecard/getLabourLines',
            uriParams: { id: p.rcId }
          }));
        }
        const [resResponse, corpRatesResponse, labourResponse] = await Promise.all(calls);

        // Stash Corporate Rate Master rows for Corp Cost lookup in the Add dialog.
        $page.variables.raCorpRatesRaw = (corpRatesResponse && corpRatesResponse.ok)
          ? ((corpRatesResponse.body && corpRatesResponse.body.items) || [])
          : [];

        if (resResponse.ok) {
          $page.variables.resourcesADP.data = (resResponse.body.items || []).map(function (r) {
            return {
              res_id:      r.resource_number,
              alloc_pk:    r.allocation_id,
              emp_name:    r.employee_name,
              emp_id:      r.employee_id,
              org_desig:   r.org_designation,
              alloc_start: r.allocation_start,
              alloc_end:   r.allocation_end,
              billing:     r.billing_status,
              res_type:    r.resource_type,
              country:     r.country_name,
              client_role: r.client_role_name,
              grade:       r.grade,
              skill:       r.skill,
              corp_cost:   r.corp_cost_per_hr != null ? String(r.corp_cost_per_hr) : '',
              bill_rate:   r.bill_rate_per_hr != null ? String(r.bill_rate_per_hr) : '',
              currency:    r.rate_currency,
              hrs_day:     r.billable_hrs_per_day,
              alloc_pct:   r.allocation_pct != null ? r.allocation_pct + '%' : ''
            };
          });
        } else {
          $page.variables.resourcesADP.data = [];
        }

        if (labourResponse && labourResponse.ok) {
          // Keep the raw labour lines (country + effective dates + bill rate) so the
          // Add dialog can filter the Client Role list by country + allocation dates
          // and auto-populate the bill rate. See raBuildRoleOptionsChain / raResolveRatesChain.
          var labourLines = (labourResponse.body && labourResponse.body.items) || [];
          $page.variables.raLabourLinesRaw = labourLines;

          var seen = {};
          var roleOpts = [];
          labourLines.forEach(function (ll) {
            var name = ll.role_name || ll.catalogue_role_name || '';
            if (name && !seen[name]) {
              seen[name] = true;
              roleOpts.push({ value: name, label: name });
            }
          });
          $page.variables.roleOptionsADP.data = roleOpts;
        } else {
          $page.variables.raLabourLinesRaw = [];
          $page.variables.roleOptionsADP.data = [];
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        $page.variables.resourcesADP.data = [];
        $page.variables.roleOptionsADP.data = [];
        $page.variables.raLabourLinesRaw = [];
      }
    }
  }

  return raSelectProjectChain;
});
