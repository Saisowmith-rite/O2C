/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime', 'ojs/ojarraydataprovider'], (DateTimeConverter, ArrayDataProvider) => {
  'use strict';

  class MainRcAdditionalInfoPage {

    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
    }

    /* Build the COLA country dropdown's data provider from a plain array variable.
       Returning a NEW ArrayDataProvider whenever colaCountryList changes forces the
       bound oj-select-many to re-read its options — mutating an ArrayDataProvider2's
       .data in place after an async load did not reliably refresh the component. */
    colaCountryDP(list) {
      return new ArrayDataProvider(Array.isArray(list) ? list : [], { keyAttributes: 'value' });
    }

    // Called by on-oj-value-changed on each COLA field.
    // Uses Number() for entryNo comparison because cell.row values from oj-table
    // templates arrive as VB reactive proxies that fail strict === against plain numbers.
    captureColaField(page, entryNo, fieldName, value) {
      var key = Number(entryNo);

      // Primary: persist into colaEntries (source of truth for save)
      try {
        var entries = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
        var entry = entries.find(function(e) { return Number(e.entryNo) === key; });
        if (entry) {
          entry[fieldName] = value;
          page.variables.colaEntries = entries;
        }
      } catch(ex) {}

      // Backup: _colaLive (merged by getColaRowsForSave as safety net)
      window._colaLive = window._colaLive || {};
      window._colaLive[key] = window._colaLive[key] || {};
      window._colaLive[key][fieldName] = value;
    }

    // Called by saveAndReturnChain to get the definitive COLA rows.
    // Reads colaEntries (kept current by the cells' two-way bindings) then overlays
    // _colaLive as a safety net. Each editable entry may target MULTIPLE countries
    // (countries[]) — fan it out into one row per country so it matches the backend's
    // per-country oc_rc_cola model (the save handler inserts one row per array element).
    getColaRowsForSave(page) {
      try {
        var base = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
        var live = window._colaLive || {};
        var rows = [];
        base.forEach(function(e) {
          var patch = live[Number(e.entryNo)];
          var merged = patch ? Object.assign({}, e, patch) : e;
          // Normalise the selected countries to a clean array of names.
          var ctys = [];
          if (Array.isArray(merged.countries))      ctys = merged.countries;
          else if (Array.isArray(merged.country))    ctys = merged.country;
          else if (typeof merged.country === 'string' && merged.country.trim()) ctys = [merged.country.trim()];
          ctys = ctys.map(function(c) { return typeof c === 'string' ? c.trim() : c; })
                     .filter(function(c) { return c; });
          // Fan out: one persisted row per country, all sharing %/description/dates.
          ctys.forEach(function(c) {
            rows.push({
              country:     c,
              colaPercent: merged.colaPercent,
              description: merged.description,
              fromDate:    merged.fromDate,
              toDate:      merged.toDate
            });
          });
        });
        window._colaLive = null;
        return rows;
      } catch(err) {
        window._colaLive = null;
        return [];
      }
    }

  }

  return MainRcAdditionalInfoPage;
});
