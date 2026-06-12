/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  class MainRcAdditionalInfoPage {

    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
    }

    // Called by on-oj-value-changed on each COLA field.
    // Updates only colaEntries (source of truth). The ADP is NOT touched here — updating it
    // would trigger an oj-table re-render that resets component displays back to stale ADP data.
    // The ADP is refreshed from colaEntries only on tab-switch (tabChangedChain) and load.
    captureColaField(page, entryNo, fieldName, value) {
      var entries = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
      var entry = entries.find(function(e) { return e.entryNo === entryNo; });
      if (!entry) { return; }
      entry[fieldName] = value;
      page.variables.colaEntries = entries;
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
