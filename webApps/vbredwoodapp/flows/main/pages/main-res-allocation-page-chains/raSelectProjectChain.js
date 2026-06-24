/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class raSelectProjectChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var name = $page.variables.selectedProjectName;
      var p = ($page.variables.RA_DATA || {})[name];

      if (!p) {
        $page.variables.ra_projId = '';
        $page.variables.ra_client = '';
        $page.variables.ra_opp = '';
        $page.variables.ra_oppId = '';
        $page.variables.ra_model = '';
        $page.variables.ra_start = '';
        $page.variables.ra_end = '';
        $page.variables.resourcesADP.data = [];
        return;
      }

      $page.variables.ra_projId = p.id;
      $page.variables.ra_client = p.client;
      $page.variables.ra_opp = p.opp;
      $page.variables.ra_oppId = p.oppId;
      $page.variables.ra_model = p.model;
      $page.variables.ra_start = p.start;
      $page.variables.ra_end = p.end;
      $page.variables.resourcesADP.data = (p.resources || []).slice();
    }
  }

  return raSelectProjectChain;
});
