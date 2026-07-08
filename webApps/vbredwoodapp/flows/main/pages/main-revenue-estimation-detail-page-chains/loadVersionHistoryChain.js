/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /*
   * Loads every version row that shares this estimation's number (the full
   * version chain V0.001, V0.002, …) into estVersions, for the Version History
   * dialog. Uses a raw fetch to the same ORDS base the other detail-page calls
   * use — the :id/versions endpoint returns all siblings by estimation_number.
   */
  class loadVersionHistoryChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';
      var estimationId = $page.variables.estimationId;
      if (!estimationId) { $page.variables.estVersions = []; return; }

      try {
        var resp = await fetch(
          ORDS_BASE + '/oc/estimations/' + estimationId + '/versions?nocache=' + Date.now(),
          { credentials: 'include', headers: { 'Accept': 'application/json' } }
        );
        var rows = [];
        if (resp.ok) {
          var body = await resp.json();
          rows = (body && body.items) || [];
        }
        // Mark the row currently displayed so the dialog flags it (VIEWING) and
        // hides its Open button. Key off the LOADED estimation's id — not the
        // estimationId page var, which can drift out of sync after a copy — so
        // the VIEWING badge always matches the banner version.
        var est = $page.variables.estimation || {};
        var currentId = est.estimation_id || estimationId;
        rows.forEach(function (r) {
          r.isCurrent = String(r.estimation_id) === String(currentId);
        });
        rows.sort(function (a, b) { return (b.estimation_id || 0) - (a.estimation_id || 0); });
        $page.variables.estVersions = rows;
      } catch (e) {
        $page.variables.estVersions = [];
      }
    }
  }

  return loadVersionHistoryChain;
});
