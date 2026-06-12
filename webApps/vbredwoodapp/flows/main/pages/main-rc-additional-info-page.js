/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  class MainRcAdditionalInfoPage {

    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
    }

    updateColaCountry(page, entryNo, newValue) {
      var entries = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
      var entry = entries.find(function(e) { return e.entryNo === entryNo; });
      if (entry) {
        entry.country = newValue || [];
      }
      page.variables.colaEntries = entries;
      this.captureColaField(page, entryNo, 'country', newValue || []);
    }

    // Called by on-oj-value-changed on each COLA field.
    // Updates colaEntries directly so data survives tab switches, and keeps _colaLive as a safety net.
    captureColaField(page, entryNo, fieldName, value) {
      window._colaLive = window._colaLive || {};
      window._colaLive[entryNo] = window._colaLive[entryNo] || {};
      window._colaLive[entryNo][fieldName] = value;

      // Persist into colaEntries so the value survives tab switch / oj-bind-if re-render
      var entries = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
      var entry = entries.find(function(e) { return e.entryNo === entryNo; });
      if (entry) {
        entry[fieldName] = value;
        page.variables.colaEntries = entries;
      }

      try {
        sessionStorage.setItem('oc_colaSnap_' + (page.variables.rateCardId || 'new'), JSON.stringify(entries));
      } catch(ex) {}
    }

    // Called by saveAndReturnChain to get the definitive COLA rows.
    // Always uses page.variables.colaEntries as the authoritative base (two-way binding
    // keeps it current for all fields including country), then merges any pending
    // _colaLive edits on top as a safety net.
    getColaRowsForSave(page) {
      var rcId = page.variables.rateCardId;
      try {
        var base = JSON.parse(JSON.stringify(page.variables.colaEntries || []));
        var liveEdits = window._colaLive || {};
        var rows = base.map(function(e) {
          var patch = liveEdits[e.entryNo];
          var merged = patch ? Object.assign({}, e, patch) : Object.assign({}, e);
          var c = merged.country;
          if (typeof c === 'string') {
            merged.country = c.trim();
          } else {
            merged.country = '';
          }
          return merged;
        });
        window._colaLive = null;
        try { sessionStorage.removeItem('oc_colaSnap_' + (rcId || 'new')); } catch(ex) {}
        return rows;
      } catch(e) {
        window._colaLive = null;
        return (page.variables.colaEntries || []).map(function(entry) {
          var c = entry.country;
          return Object.assign({}, entry, {
            country: typeof c === 'string' ? c.trim() : ''
          });
        });
      }
    }

  }

  return MainRcAdditionalInfoPage;
});
