/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['ojs/ojconverter-datetime', 'ojs/ojcontext', 'require'], (DateTimeConverter, Context, require) => {
  'use strict';

  class MainRevenueEstimationsPage {}

  MainRevenueEstimationsPage.prototype.getDateConverter = function(appDateFormat) {
    return new DateTimeConverter.IntlDateTimeConverter({ pattern: appDateFormat || 'yyyy-MM-dd' });
  };

  // Earliest Project Start Date a new estimation may use: today minus 3 months.
  // Backdating beyond this is blocked in the date picker and by validation.
  // Returned as an ISO date string (yyyy-MM-dd), which is what oj-input-date's
  // `min` attribute expects regardless of the display converter.
  MainRevenueEstimationsPage.prototype.getMinStartDate = function() {
    var d = new Date();
    d.setMonth(d.getMonth() - 3);
    var m = String(d.getMonth() + 1).padStart(2, '0');
    var day = String(d.getDate()).padStart(2, '0');
    return d.getFullYear() + '-' + m + '-' + day;
  };

  // Earliest date allowed for Project End Date / Transition End Date: the day
  // after the chosen Project Start Date, so both must fall strictly after it.
  // Returns null when no start date is set yet (no constraint). startDate is an
  // ISO string (yyyy-MM-dd or yyyy-MM-ddTHH:mm:ss) as stored by oj-input-date.
  MainRevenueEstimationsPage.prototype.getMinEndDate = function(startDate) {
    if (!startDate) { return null; }
    var parts = String(startDate).substring(0, 10).split('-');
    var y = parseInt(parts[0], 10), mo = parseInt(parts[1], 10), d = parseInt(parts[2], 10);
    if (isNaN(y) || isNaN(mo) || isNaN(d)) { return null; }
    var dt = new Date(y, mo - 1, d + 1); // +1 day; Date normalizes month/year rollover
    var m = String(dt.getMonth() + 1).padStart(2, '0');
    var day = String(dt.getDate()).padStart(2, '0');
    return dt.getFullYear() + '-' + m + '-' + day;
  };

  // Latest date allowed for Transition End Date: the transition period
  // (Transition End Date - Project Start Date) may be at most 12 months, so the
  // cap is Project Start Date + 12 calendar months (inclusive). Returns null
  // when no start date is set yet (no constraint). startDate is an ISO string.
  MainRevenueEstimationsPage.prototype.getMaxTransitionDate = function(startDate) {
    if (!startDate) { return null; }
    var parts = String(startDate).substring(0, 10).split('-');
    var y = parseInt(parts[0], 10), mo = parseInt(parts[1], 10), d = parseInt(parts[2], 10);
    if (isNaN(y) || isNaN(mo) || isNaN(d)) { return null; }
    var dt = new Date(y, mo - 1 + 12, d); // +12 months; Date normalizes year rollover
    var m = String(dt.getMonth() + 1).padStart(2, '0');
    var day = String(dt.getDate()).padStart(2, '0');
    return dt.getFullYear() + '-' + m + '-' + day;
  };

  // Latest date allowed for Project End Date: the overall project duration
  // (Project End Date - Project Start Date) may be at most 7 years, so the cap
  // is Project Start Date + 7 years (inclusive). Returns null when no start date
  // is set yet (no constraint). startDate is an ISO string.
  MainRevenueEstimationsPage.prototype.getMaxEndDate = function(startDate) {
    if (!startDate) { return null; }
    var parts = String(startDate).substring(0, 10).split('-');
    var y = parseInt(parts[0], 10), mo = parseInt(parts[1], 10), d = parseInt(parts[2], 10);
    if (isNaN(y) || isNaN(mo) || isNaN(d)) { return null; }
    var dt = new Date(y + 7, mo - 1, d); // +7 years; Date normalizes day rollover
    var m = String(dt.getMonth() + 1).padStart(2, '0');
    var day = String(dt.getDate()).padStart(2, '0');
    return dt.getFullYear() + '-' + m + '-' + day;
  };

  // Validate an oj-validation-group by id. On invalid, reveal the inline messages
  // under each field and focus the first invalid one. Returns true when valid.
  MainRevenueEstimationsPage.prototype.checkValidationGroup = function(trackerId) {
    var tracker = document.getElementById(trackerId || 'tracker');
    if (!tracker) return true;
    if (tracker.valid === 'valid') return true;
    tracker.showMessages();
    Context.getPageContext().getBusyContext().whenReady().then(function () {
      tracker.focusOn('@firstInvalidShown');
    });
    return false;
  };

  function _deepClone(fc) {
    return JSON.parse(JSON.stringify(fc));
  }

  function _findKeywordFilters(filterCriterion, keywords) {
    if (!filterCriterion) { return null; }
    if (filterCriterion.text && filterCriterion.matchBy === 'phrase') {
      keywords.push(filterCriterion.text);
      return true;
    }
    if (Array.isArray(filterCriterion.criteria)) {
      const { criteria } = filterCriterion;
      for (let i = criteria.length - 1; i > -1; i--) {
        if (_findKeywordFilters(criteria[i], keywords)) {
          criteria.splice(i, 1);
        }
      }
    }
    return false;
  }

  function _normalizeCompoundFilter(filter) {
    if (!filter || !filter.criteria || filter.criteria.length === 0) { return null; }
    if (filter.criteria.length === 1) { return filter.criteria[0]; }
    return filter;
  }

  function _splitIntoWords(text) {
    let tokens = text.split(/\W/);
    tokens = Array.isArray(tokens) ? tokens : [];
    for (let i = tokens.length - 1; i > -1; i--) {
      if (!tokens[i]) { tokens.splice(i, 1); }
    }
    return tokens;
  }

  function _buildKeywordToFilter(keywordFilterAttributes, text) {
    const criteria = [];
    keywordFilterAttributes.forEach(attributeName => {
      _splitIntoWords(text).forEach(val => {
        criteria.push({ op: '$co', attribute: attributeName, value: val });
      });
    });
    return _normalizeCompoundFilter({ op: '$or', criteria });
  }

  function _convertAttributeFilterToAttributeFilterExpr(fc) {
    if (!fc.op || fc.attribute || typeof fc.value !== 'object') { return fc; }
    const path = [];
    let value = fc.value;
    let done = true;
    do {
      const keys = Object.keys(value);
      const key = keys[0];
      value = value[key];
      path.push(key);
      done = (value === null || Array.isArray(value) || typeof value !== 'object');
    } while (!done);
    return { op: fc.op, attribute: path.join('.'), value };
  }

  function _convertToRAMP(fc) {
    if (!fc) { return fc; }
    if (!Array.isArray(fc.criteria)) {
      return _convertAttributeFilterToAttributeFilterExpr(fc);
    }
    if (Array.isArray(fc.criteria) && fc.op) {
      for (let i = 0; i < fc.criteria.length; i++) {
        let f = fc.criteria[i];
        fc.criteria[i] = Array.isArray(f.criteria) ? _convertToRAMP(f) : _convertAttributeFilterToAttributeFilterExpr(f);
      }
    }
    return fc;
  }

  MainRevenueEstimationsPage.prototype.getSearchMapFilterCriterion = function (keywordFilterAttributes) {
    if (!this._searchMapFilterCriterion) {
      this._searchMapFilterCriterion = fc => {
        if (!fc) { return null; }
        const filterCriterion = _deepClone(fc);
        const criteria = [];

        const keywords = [];
        _findKeywordFilters(filterCriterion, keywords);

        if (Array.isArray(filterCriterion.criteria) && filterCriterion.$tag === '_root_') {
          filterCriterion.criteria.forEach(f => { criteria.push(f); });
        } else if (keywords.length === 0) {
          criteria.push(filterCriterion);
        }

        keywords.forEach(text => {
          const filter = _buildKeywordToFilter(keywordFilterAttributes, text);
          if (filter) { criteria.push(filter); }
        });

        return _convertToRAMP(_normalizeCompoundFilter({ op: '$and', criteria }));
      };
    }
    return this._searchMapFilterCriterion;
  };

  /* =========================================================================
   * CSV / Excel export toolkit (from ExportExcel_VBS).
   *
   * Kept here in the page module ("JavaScript tab") so the action chains carry
   * no inline logic and simply call these functions. xlsx is only needed by the
   * Excel helpers, so it is loaded on demand via requirejs there — this keeps
   * plain CSV export (and page load) independent of the 881 KB xlsx library.
   * ======================================================================= */

  // ORDS backend base (same as the detail page chains) — used to pull the
  // per-estimation header fields that the list endpoint does not return.
  var ORDS_BASE = 'https://ords-sit.rite.digital/ords/o2c_dev';

  // Status codes are stored compact; show the same friendly label as the chips.
  var STATUS_LABELS = {
    Draft: 'Draft', PendingL1: 'Pending L1', PendingL2: 'Pending L2',
    Approved: 'Approved', Rejected: 'Rejected', Cancelled: 'Cancelled'
  };

  // Format an ISO-ish date string (yyyy-mm-dd...) as dd/mm/yyyy, matching the app.
  function formatDateDMY(value) {
    if (!value) { return ''; }
    var parts = String(value).substring(0, 10).split('-');
    if (parts.length !== 3) { return String(value); }
    return parts[2] + '/' + parts[1] + '/' + parts[0];
  }

  // Inclusive month count between two ISO dates — matches the detail page /
  // New Estimation dialog (01-Jan → 31-Dec = 12 months).
  function inclusiveMonths(startDate, endDate) {
    if (!startDate || !endDate) { return ''; }
    var sp = String(startDate).substring(0, 10).split('-');
    var ep = String(endDate).substring(0, 10).split('-');
    var sy = parseInt(sp[0], 10), sm = parseInt(sp[1], 10);
    var ey = parseInt(ep[0], 10), em = parseInt(ep[1], 10);
    if (isNaN(sy) || isNaN(sm) || isNaN(ey) || isNaN(em)) { return ''; }
    var m = (ey - sy) * 12 + (em - sm) + 1;
    return m < 0 ? 0 : m;
  }

  // Load the xlsx library on demand (path registered in app-flow.json requirejs).
  function loadXlsx() {
    return new Promise(function (resolve, reject) {
      require(['xlsx'], resolve, reject);
    });
  }

  function exportTimestamp() {
    var d = new Date();
    function p(n) { return String(n).padStart(2, '0'); }
    return d.getFullYear() + p(d.getMonth() + 1) + p(d.getDate()) +
           '_' + p(d.getHours()) + p(d.getMinutes()) + p(d.getSeconds());
  }

  // Drain a JET data provider (the filtered estimationsDPV) into a plain array.
  async function drainDataProvider(dataProvider) {
    var rows = [];
    if (!dataProvider || typeof dataProvider.fetchFirst !== 'function') { return rows; }
    var iterator = dataProvider.fetchFirst({ size: 200 })[Symbol.asyncIterator]();
    var result = await iterator.next();
    while (result && result.value) {
      var data = result.value.data || [];
      for (var i = 0; i < data.length; i++) { rows.push(data[i]); }
      if (result.done) { break; }
      result = await iterator.next();
    }
    return rows;
  }

  // Read-only fetch of a single estimation's header (dates, rate card, etc.) —
  // the list endpoint omits these, so the detail endpoint is queried per row.
  // Returns {} on any failure so one bad row never fails the whole export.
  async function fetchEstimationDetail(estimationId) {
    if (!estimationId) { return {}; }
    try {
      var resp = await fetch(ORDS_BASE + '/oc/estimations/' + estimationId, {
        credentials: 'include', headers: { 'Accept': 'application/json' }
      });
      if (!resp.ok && resp.status !== 304) { return {}; }
      // ORDS HTP.P handlers may return the JSON as a text/html string body.
      var body;
      try { body = JSON.parse(await resp.text()); } catch (e) { return {}; }
      return (body && Array.isArray(body.items) && body.items.length > 0) ? body.items[0] : (body || {});
    } catch (e) {
      return {};
    }
  }

  // Apply an async task to every item with bounded concurrency; results preserve
  // input order. Keeps the per-row detail fetches from firing all at once.
  async function mapWithConcurrency(items, limit, task) {
    var results = new Array(items.length);
    var cursor = 0;
    async function worker() {
      while (cursor < items.length) {
        var i = cursor++;
        results[i] = await task(items[i], i);
      }
    }
    var pool = [];
    var n = Math.min(limit, items.length);
    for (var w = 0; w < n; w++) { pool.push(worker()); }
    await Promise.all(pool);
    return results;
  }

  // Fetch the rows currently shown in the table (filtered view, falling back to
  // the full set), enrich each with the detail-only fields (Rate Card, project
  // dates, transition date, duration), and reshape into the { header: value }
  // objects the CSV / Excel exporters consume. Returns { data, fileName }.
  MainRevenueEstimationsPage.prototype.getEstimationsExportData = async function (dataProvider, allEstimations, rateCardsRaw) {
    var rows = await drainDataProvider(dataProvider);
    if (!rows.length) { rows = (allEstimations || []).slice(); }
    if (!rows.length) { return { data: [], fileName: 'Project_Estimations_' + exportTimestamp() }; }

    // rate_card_id -> rate_card_number, from the rate cards already loaded by the
    // list page (so the Rate Card column shows RC-… even if the detail row only
    // carries the FK id).
    var rcNumById = {};
    (rateCardsRaw || []).forEach(function (rc) {
      if (rc && rc.rate_card_id != null) {
        rcNumById[rc.rate_card_id] = rc.rate_card_number || String(rc.rate_card_id);
      }
    });

    // Pull each estimation's header detail (bounded concurrency, read-only).
    var details = await mapWithConcurrency(rows, 8, function (row) {
      return fetchEstimationDetail(row.estimation_id);
    });

    var data = rows.map(function (row, i) {
      var d     = details[i] || {};
      var start = d.startDate || d.start_date || '';
      var end   = d.endDate   || d.end_date   || '';
      var trans = d.transitionEndDate || d.transition_end_date || d.transition_end || '';
      var rcId  = d.rateCardId || d.rate_card_id || null;
      var rcNum = d.rateCardNumber || d.rate_card_number || (rcId != null ? rcNumById[rcId] : '') || '';
      var dur   = d.durationMonths || d.duration_months || inclusiveMonths(start, end);

      return {
        'Estimation #':        row.estimation_number || '',
        'Client':              row.client_name || '',
        'Opportunity':         row.opportunity_name || '',
        'Revenue Model':       row.revenue_model || '',
        'Rate Card':           rcNum,
        'Contract #':          row.contract_number || '',
        'Project #':           row.project_number || '',
        'Currency':            row.currency_code || '',
        'Status':              STATUS_LABELS[row.status] || row.status || '',
        'Version':             row.version_no || '',
        'Project Start Date':  formatDateDMY(start),
        'Project End Date':    formatDateDMY(end),
        'Transition End Date': formatDateDMY(trans),
        'Duration (Months)':   (dur === '' || dur == null) ? '' : dur
      };
    });

    return { data: data, fileName: 'Project_Estimations_' + exportTimestamp() };
  };

  // Parse an uploaded CSV file into an array of row objects keyed by header.
  MainRevenueEstimationsPage.prototype.readCSVFile = function (file) {
    return new Promise(function (resolve, reject) {
      if (!file) { resolve([]); return; }
      var reader = new FileReader();
      reader.onload = function (e) {
        var lines = e.target.result.split(/\r?\n/).filter(function (l) { return l.trim() !== ''; });
        if (lines.length === 0) { resolve([]); return; }
        var headers = lines[0].split(',').map(function (h) { return h.trim(); });
        var out = [];
        for (var i = 1; i < lines.length; i++) {
          var values = lines[i].split(',');
          var obj = {};
          headers.forEach(function (header, idx) {
            obj[header] = values[idx] ? values[idx].trim() : '';
          });
          out.push(obj);
        }
        resolve(out);
      };
      reader.onerror = reject;
      reader.readAsText(file);
    });
  };

  // Export an array of row objects to a downloaded CSV. Headers are the keys of
  // the first row. Cells are quoted per RFC 4180 (embedded quotes doubled) and a
  // UTF-8 BOM is prefixed so Excel opens the file with the correct encoding.
  MainRevenueEstimationsPage.prototype.exportToCSV = function (data, fileName) {
    if (!data || data.length === 0) { return; }
    var headers = Object.keys(data[0]);
    function cell(v) {
      var s = (v === null || v === undefined) ? '' : String(v);
      if (/[",\r\n]/.test(s)) { s = '"' + s.replace(/"/g, '""') + '"'; }
      return s;
    }
    var csvRows = [headers.map(cell).join(',')];
    data.forEach(function (row) {
      csvRows.push(headers.map(function (h) { return cell(row[h]); }).join(','));
    });
    var csv = String.fromCharCode(0xFEFF) + csvRows.join('\r\n');
    var blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
    var link = document.createElement('a');
    link.href = URL.createObjectURL(blob);
    link.download = (fileName || 'export') + '.csv';
    document.body.appendChild(link);
    link.click();
    document.body.removeChild(link);
    setTimeout(function () { URL.revokeObjectURL(link.href); }, 1000);
  };

  // Import the first sheet of an .xlsx file as an array of row objects.
  MainRevenueEstimationsPage.prototype.importxlsx = async function (file) {
    if (!file) { return []; }
    var XLSX = await loadXlsx();
    var workbook = XLSX.read(await file.arrayBuffer(), { type: 'array' });
    var worksheet = workbook.Sheets[workbook.SheetNames[0]];
    return XLSX.utils.sheet_to_json(worksheet);
  };

  // Export an array of row objects to a downloaded .xlsx file.
  MainRevenueEstimationsPage.prototype.exportToExcel = async function (data, fileName, sheetName) {
    if (!data || data.length === 0) { return; }
    var XLSX = await loadXlsx();
    var worksheet = XLSX.utils.json_to_sheet(data);
    var workbook = XLSX.utils.book_new();
    XLSX.utils.book_append_sheet(workbook, worksheet, sheetName || 'Sheet1');
    XLSX.writeFile(workbook, (fileName || 'export') + '.xlsx');
  };

  return MainRevenueEstimationsPage;
});
