/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /*
   * Populates gi_countries (the LOV feeding the "Applicable Countries"
   * oj-combobox-many on both the Annual Rate Discount and Contractor COLA rows)
   * with the DISTINCT countries that actually appear on the estimation's linked
   * rate card — NOT the full Country master. COLA / rate-discount scope can only
   * apply to countries the rate card prices, so the dropdown must be limited to
   * those (e.g. a rate card with only India labour lines shows only India).
   *
   * Source: GET /oc/estimations/:id/rc-client-roles — one row per labour line for
   * the estimation's rate card (see migration 49_rc_client_roles_country_dates),
   * each carrying a `country` name. This is the same rate-card-filtered feed the
   * RLS "Add Resource" dialog uses for its Client Role dropdown, reached via a
   * direct fetch because the endpoint is not registered in the callRest descriptor
   * (see loadRlsChain.js).
   *
   * Fallback: if the rate-card fetch fails outright (network / HTTP error), we
   * degrade to the full active Country master so the screen stays usable rather
   * than showing an empty dropdown. A rate card that legitimately has no labour
   * lines yields an empty list (nothing to scope COLA to).
   */
  class loadCountriesChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var estimationId = $page.variables.estimationId;
      if (!estimationId) return;

      var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

      try {
        /* limit=10000 so every labour line is returned in one page — the default
         * ORDS collection-feed page size would truncate a large rate card and
         * silently drop some of its countries from the dropdown. */
        var response = await fetch(
          ORDS_BASE + '/oc/estimations/' + estimationId + '/rc-client-roles?limit=10000',
          { credentials: 'include', headers: { 'Accept': 'application/json' } }
        );
        if (!response.ok) {
          throw new Error('HTTP ' + response.status);
        }

        var body = await response.json();
        var rows = (body && body.items) || [];

        /* Distinct, non-empty country names from the rate card's labour lines. */
        var seen = {}, opts = [];
        rows.forEach(function (r) {
          var name = (r && r.country != null) ? String(r.country).trim() : '';
          if (name && !seen[name]) {
            seen[name] = true;
            opts.push({ value: name, label: name });
          }
        });

        opts.sort(function (a, b) {
          return (a.label || '').localeCompare(b.label || '');
        });

        $page.variables.gi_countries = opts;

      } catch (err) {
        if (err && err.name === 'AbortError') return;
        console.error('[loadCountries] rate-card countries failed, falling back to master:', err && (err.message || err));
        await this._loadMasterCountriesFallback(context);
      }
    }

    /* Degraded fallback: all active countries from the Country master, sorted by
     * name (the pre-existing behaviour before rate-card filtering was added). */
    async _loadMasterCountriesFallback(context) {
      const { $page } = context;
      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_masters/getCountries'
        });
        if (!response.ok) return;

        var items = (response.body && response.body.items) || [];
        var opts = items
          .filter(function (c) {
            return String(c.status || '').toLowerCase() === 'active';
          })
          .map(function (c) {
            return { value: c.country_name, label: c.country_name };
          });
        opts.sort(function (a, b) {
          return (a.label || '').localeCompare(b.label || '');
        });

        $page.variables.gi_countries = opts;
      } catch (err) {
        console.error('[loadCountries] master fallback failed:', err && (err.message || err));
      }
    }
  }

  return loadCountriesChain;
});
