/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  class MainRcAdditionalInfoPage {

    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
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
    // Reads colaEntries (kept current by captureColaField) then overlays _colaLive
    // as a safety net in case any field change missed the primary update.
    getColaRowsForSave(page) {
      try {
        var base = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
        var live = window._colaLive || {};
        var rows = base.map(function(e) {
          var patch = live[Number(e.entryNo)];
          var merged = patch ? Object.assign({}, e, patch) : e;
          var c = merged.country;
          merged.country = typeof c === 'string' ? c.trim() : '';
          return merged;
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
