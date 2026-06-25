/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * vbEnter loader for Timesheet. Loads the live project list, builds the
   * project dropdown + a name -> header lookup map, then selects the first
   * project (which triggers tsSelectProjectChain to load that project's
   * monthly timesheet headers from ORDS).
   */
  class loadTsProjectsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_accrual/getAccrualProjects'
        });
        if (!response.ok) return;

        const projects = response.body.items || [];
        const map = {};
        const opts = projects.map(function (p) {
          map[p.project_name] = {
            projPk:   p.project_id,
            id:       p.project_number,
            client:   p.customer_name,
            opp:      p.opportunity_name,
            model:    p.revenue_model,
            currency: p.currency_code,
            start:    p.project_start_date,
            end:      p.project_end_date
          };
          return { value: p.project_name, label: p.project_name };
        });

        $page.variables.tsProjectsMap = map;
        $page.variables.projectNameOptionsADP.data = opts;

        if (opts.length) {
          $page.variables.selectedProjectName = opts[0].value;
          await Actions.callChain(context, { chain: 'tsSelectProjectChain' });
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

  return loadTsProjectsChain;
});
