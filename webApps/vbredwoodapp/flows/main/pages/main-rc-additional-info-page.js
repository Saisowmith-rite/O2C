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
    // Accumulates changes in window._colaLive and writes a full snapshot to sessionStorage.
    captureColaField(page, entryNo, fieldName, value) {
      window._colaLive = window._colaLive || {};
      window._colaLive[entryNo] = window._colaLive[entryNo] || {};
      window._colaLive[entryNo][fieldName] = value;
      var base = page.variables.colaEntries || [];
      var live = window._colaLive;
      var snap = base.map(function(e) {
        var p = live[e.entryNo];
        return p ? Object.assign({}, e, p) : e;
      });
      try {
        sessionStorage.setItem('oc_colaSnap_' + (page.variables.rateCardId || 'new'), JSON.stringify(snap));
      } catch(ex) {}
    }

    // Called by saveAndReturnChain to get the definitive COLA rows.
    // Prefers the sessionStorage snapshot (most up-to-date), falls back to merging
    // window._colaLive over the page variable array.
    getColaRowsForSave(page) {
      var rcId = page.variables.rateCardId;
      var snapKey = 'oc_colaSnap_' + (rcId || 'new');
      try {
        var snapStr = sessionStorage.getItem(snapKey);
        if (snapStr) {
          var snap = JSON.parse(snapStr);
          if (Array.isArray(snap) && snap.length > 0) {
            try { sessionStorage.removeItem(snapKey); } catch(ex) {}
            window._colaLive = null;
            return snap;
          }
        }
      } catch(e) {}
      var liveEdits = window._colaLive || {};
      var rows = (page.variables.colaEntries || []).map(function(e) {
        var patch = liveEdits[e.entryNo];
        return patch ? Object.assign({}, e, patch) : e;
      });
      window._colaLive = null;
      return rows;
    }

  }

  return MainRcAdditionalInfoPage;
});
