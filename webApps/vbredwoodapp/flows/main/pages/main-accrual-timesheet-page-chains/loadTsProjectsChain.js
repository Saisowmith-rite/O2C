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

        // If opened from Accrual Detail ("View Timesheet"), preselect the period
        // and project so that month's timesheet loads automatically. Set the
        // period BEFORE the project name so tsSelectProjectChain reads the right
        // year/month when its onValueChanged fires.
        if ($page.variables.year != null) { $page.variables.tsYear = $page.variables.year; }
        if ($page.variables.month != null) { $page.variables.tsMonth = $page.variables.month; }

        var preselect = $page.variables.projectName;
        if (preselect && map[preselect]) {
          $page.variables.selectedProjectName = preselect;
        }
        // Otherwise do NOT auto-select — the user picks one. Selecting it
        // (selectedProjectName onValueChanged) triggers tsSelectProjectChain.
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
