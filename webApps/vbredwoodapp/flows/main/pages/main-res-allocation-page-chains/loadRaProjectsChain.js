/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * vbEnter loader for Resource Allocation. Pulls the live project list,
   * builds the project-name dropdown and a name -> header lookup map, then
   * selects the first project (which triggers raSelectProjectChain to load
   * that project's resource lines from ORDS).
   */
  class loadRaProjectsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const [response, ctryRes, oppRes] = await Promise.all([
          Actions.callRest(context, { endpoint: 'oc_accrual/getAccrualProjects' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovActiveCountries' }),
          Actions.callRest(context, { endpoint: 'oc_lov/lovOpportunities' })
        ]);
        if (!response.ok) return;

        // opportunity_id -> opportunity_code map (project header feed has no code).
        const oppCodeById = {};
        if (oppRes.ok) {
          (oppRes.body.items || []).forEach(function (o) {
            oppCodeById[o.opportunity_id] = o.opportunity_code;
          });
        }

        // Country name -> id map + live dropdown (country_id is required on save).
        if (ctryRes.ok) {
          const cmap = {};
          const copts = (ctryRes.body.items || []).map(function (c) {
            cmap[c.country_name] = c.country_id;
            return { value: c.country_name, label: c.country_name };
          });
          $page.variables.raCountryMap = cmap;
          $page.variables.countryOptionsADP.data = copts;
        }

        const projects = response.body.items || [];
        const map = {};
        const opts = projects.map(function (p) {
          map[p.project_name] = {
            projPk: p.project_id,
            id:     p.project_number,
            client: p.customer_name,
            opp:    p.opportunity_name,
            oppId:  p.opportunity_id,
            oppCode: oppCodeById[p.opportunity_id] || '',
            model:  p.revenue_model,
            start:  p.project_start_date,
            end:    p.project_end_date,
            rcId:   p.rate_card_id
          };
          return { value: p.project_name, label: p.project_name };
        });

        $page.variables.raProjectsMap = map;
        $page.variables.projectNameOptionsADP.data = opts;

        // If opened from the projects list with a projectName param, preselect it
        // (selectedProjectName onValueChanged → raSelectProjectChain loads that
        // project's header + resources). Otherwise the user picks from the dropdown.
        if ($page.variables.projectName && map[$page.variables.projectName]) {
          $page.variables.selectedProjectName = $page.variables.projectName;
        }
      } catch (err) {
        if (err.name === 'AbortError') return;
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load projects.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return loadRaProjectsChain;
});
