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

  // Columns exported, in the same order they appear in the on-screen table.
  var EXPORT_COLUMNS = [
    { header: 'Estimation #',  field: 'estimation_number' },
    { header: 'Client',        field: 'client_name' },
    { header: 'Opportunity',   field: 'opportunity_name' },
    { header: 'Revenue Model', field: 'revenue_model' },
    { header: 'Contract #',    field: 'contract_number' },
    { header: 'Project #',     field: 'project_number' },
    { header: 'Currency',      field: 'currency_code' },
    { header: 'Status',        field: 'status' },
    { header: 'Version',       field: 'version_no' }
  ];

  // Status codes are stored compact; show the same friendly label as the chips.
  var STATUS_LABELS = {
    Draft: 'Draft', PendingL1: 'Pending L1', PendingL2: 'Pending L2',
    Approved: 'Approved', Rejected: 'Rejected', Cancelled: 'Cancelled'
  };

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

  // Fetch the rows currently shown in the table (filtered view, falling back to
  // the full set) and reshape them into the { header: value } objects the CSV /
  // Excel exporters consume. Returns { data, fileName }.
  MainRevenueEstimationsPage.prototype.getEstimationsExportData = async function (dataProvider, allEstimations) {
    var rows = await drainDataProvider(dataProvider);
    if (!rows.length) { rows = (allEstimations || []).slice(); }
    var data = rows.map(function (row) {
      var obj = {};
      EXPORT_COLUMNS.forEach(function (c) {
        var val = row[c.field];
        if (c.field === 'status') { val = STATUS_LABELS[val] || val; }
        obj[c.header] = (val === null || val === undefined) ? '' : val;
      });
      return obj;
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
