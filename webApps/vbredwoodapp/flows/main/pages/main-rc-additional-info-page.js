/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime'], (DateTimeConverter) => {
  'use strict';

  class MainRcAdditionalInfoPage {

    getDateConverter(appDateFormat) {
      return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
    }

    // Returns a plain JS array for the country value binding.
    // _colaLive and _colaDisplay are plain JS globals — VB's reactive system never
    // touches them, so Array.isArray() always works and the value survives any
    // VB immutable-clone of colaEntries (which resets the `any`-typed country field).
    getColaCountry(page, entryNo) {
      // Fast path: most-recent user selection (or seeded value)
      if (window._colaLive && window._colaLive[entryNo] && window._colaLive[entryNo].country) {
        var c = window._colaLive[entryNo].country;
        if (Array.isArray(c) && c.length > 0) return c;
        if (typeof c === 'string' && c.trim()) return c.split(',');
      }
      // Fallback: initial seed value (set once on page load, never reset by VB)
      if (window._colaDisplay && window._colaDisplay[entryNo] !== undefined) {
        var d = window._colaDisplay[entryNo];
        if (Array.isArray(d) && d.length > 0) return d;
        if (typeof d === 'string' && d.trim()) return d.split(',');
        return [];
      }
      return [];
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
          // Normalise country to a plain string (VB initialises type:any as {})
          var c = merged.country;
          if (Array.isArray(c)) {
            merged.country = c.length > 0 ? c.join(',') : '';
          } else if (typeof c === 'string') {
            merged.country = c.trim();
          } else {
            merged.country = '';   // handles {}, null, undefined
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
            country: Array.isArray(c) ? c.join(',') : (c || '')
          });
        });
      }
    }

  }

  return MainRcAdditionalInfoPage;
});
