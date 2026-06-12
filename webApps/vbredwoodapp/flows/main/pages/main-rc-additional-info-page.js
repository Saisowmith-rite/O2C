/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  class MainRcAdditionalInfoPage {

    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
    }

    // Called by on-oj-value-changed on each COLA field.
    // Updates colaEntries (source of truth) and colaEntriesADP.data (oj-table display).
    captureColaField(page, entryNo, fieldName, value) {
      var entries = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
      var entry = entries.find(function(e) { return e.entryNo === entryNo; });
      if (!entry) { return; }
      entry[fieldName] = value;
      page.variables.colaEntries = entries;
      // Setting .data (not a row property) is permitted by VB state management
      try { page.variables.colaEntriesADP.data = entries; } catch(ex) {}
    }

    // Called by saveAndReturnChain to get the definitive COLA rows.
    getColaRowsForSave(page) {
      try {
        var rows = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
        return rows.map(function(e) {
          var c = e.country;
          e.country = typeof c === 'string' ? c.trim() : '';
          return e;
        });
      } catch(err) {
        return [];
      }
    }

  }

  return MainRcAdditionalInfoPage;
});
