/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * vbEnter loader for Client Calendar. The calendar ORDS endpoint is keyed by
   * customer_id + country_id, but the screen works in names, so this builds
   * name -> id lookup maps from the live Customer / Country masters and the
   * client/location dropdowns, then triggers ccClientChangeChain to load the
   * calendar for the first client + location.
   */
  class loadCcMastersChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      async function fetchItems(endpoint) {
        try {
          const res = await Actions.callRest(context, { endpoint });
          return (res.ok && res.body.items) ? res.body.items : [];
        } catch (e) { return []; }
      }

      const [customers, countries, opps, projects] = await Promise.all([
        fetchItems('oc_lov/lovActiveCustomers'),
        fetchItems('oc_lov/lovActiveCountries'),
        fetchItems('oc_lov/lovOpportunities'),
        fetchItems('oc_accrual/getAccrualProjects')
      ]);

      // (client_name|opportunity_name) -> project_code (project_number), used to
      // call RitePulse client_calendar. On collision keep the most recent
      // project (highest project_id).
      const projCodeMap = {};
      projects.forEach(function (p) {
        var key = (p.customer_name || '') + '|' + (p.opportunity_name || '');
        var prev = projCodeMap[key];
        if (!prev || Number(p.project_id) > Number(prev.pk)) {
          projCodeMap[key] = { code: p.project_number, pk: p.project_id };
        }
      });
      const ccProjectCodeMap = {};
      Object.keys(projCodeMap).forEach(function (k) { ccProjectCodeMap[k] = projCodeMap[k].code; });
      $page.variables.ccProjectCodeMap = ccProjectCodeMap;

      const clientMap = {}, countryMap = {};
      const clientOpts = customers.map(function (c) {
        clientMap[c.customer_name] = c.customer_id;
        return { value: c.customer_name, label: c.customer_name };
      });
      const locOpts = countries.map(function (c) {
        countryMap[c.country_name] = c.country_id;
        return { value: c.country_name, label: c.country_name };
      });

      $page.variables.ccClientMap = clientMap;
      $page.variables.ccCountryMap = countryMap;
      $page.variables.ccOppList = opps;
      $page.variables.clientOptionsADP.data = clientOpts;
      $page.variables.locationOptionsADP.data = locOpts;

      if (clientOpts.length) $page.variables.selectedClient = clientOpts[0].value;
      if (locOpts.length)    $page.variables.selectedLocation = locOpts[0].value;

      await Actions.callChain(context, { chain: 'ccClientChangeChain' });
    }
  }

  return loadCcMastersChain;
});
