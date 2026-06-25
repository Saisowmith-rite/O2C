/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Loads the Opportunity dropdown for the client currently selected in the
   * add/edit-project dialog. Fired (via oppReloadTrigger) on client change and
   * when opening the dialog for edit.
   *
   * Calls oc.lov/opportunities?customer_id=… so only that client's opportunities
   * come back, and rebuilds the name -> id [projOppMap] and name -> code
   * [projOppCodeMap] lookups. If an opportunity is already selected (edit case),
   * its code is written back into the read-only Opportunity Code field.
   */
  class loadOppsForClientChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rec = $page.variables.newProjectRecord || {};
      var cid = ($page.variables.projClientMap || {})[rec.client];

      if (cid == null) {
        $page.variables.oppOptionsADP.data = [];
        $page.variables.projOppMap = {};
        $page.variables.projOppCodeMap = {};
        return;
      }

      try {
        var res = await Actions.callRest(context, {
          endpoint: 'oc_lov/lovOpportunities',
          parameters: { customer_id: cid }
        });
        var items = (res.ok && res.body.items) ? res.body.items : [];

        var oppMap = {}, codeMap = {};
        $page.variables.oppOptionsADP.data = items.map(function (o) {
          oppMap[o.opportunity_name] = o.opportunity_id;
          codeMap[o.opportunity_name] = o.opportunity_code;
          return { value: o.opportunity_name, label: o.opportunity_name };
        });
        $page.variables.projOppMap = oppMap;
        $page.variables.projOppCodeMap = codeMap;

        // Edit case: an opportunity is already chosen — show its code.
        if (rec.opportunity && codeMap[rec.opportunity]) {
          $page.variables.newProjectRecord =
            Object.assign({}, $page.variables.newProjectRecord, { opportunity_id: codeMap[rec.opportunity] });
        }
      } catch (e) {
        if (e && e.name === 'AbortError') return;
        $page.variables.oppOptionsADP.data = [];
        $page.variables.projOppMap = {};
        $page.variables.projOppCodeMap = {};
      }
    }
  }

  return loadOppsForClientChain;
});
