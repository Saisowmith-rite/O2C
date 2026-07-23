/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  // Columns exported, in the same order they appear in the on-screen table.
  const EXPORT_COLUMNS = [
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

  // Status codes are stored compact; show the same friendly label as the table chips.
  const STATUS_LABELS = {
    Draft: 'Draft',
    PendingL1: 'Pending L1',
    PendingL2: 'Pending L2',
    Approved: 'Approved',
    Rejected: 'Rejected',
    Cancelled: 'Cancelled'
  };

  // Drain a JET data provider (here the filtered estimationsDPV) into a flat array
  // so the export reflects exactly what the search/filter currently shows.
  async function fetchAllRows(dataProvider) {
    const rows = [];
    if (!dataProvider || typeof dataProvider.fetchFirst !== 'function') { return rows; }
    const iterator = dataProvider.fetchFirst({ size: 200 })[Symbol.asyncIterator]();
    let result = await iterator.next();
    while (result && result.value) {
      const data = result.value.data || [];
      for (let i = 0; i < data.length; i++) { rows.push(data[i]); }
      if (result.done) { break; }
      result = await iterator.next();
    }
    return rows;
  }

  // Quote a value per RFC 4180: wrap in double quotes and double any embedded
  // quote whenever it contains a comma, quote or newline.
  function csvCell(value) {
    let s = (value === null || value === undefined) ? '' : String(value);
    if (/[",\r\n]/.test(s)) {
      s = '"' + s.replace(/"/g, '""') + '"';
    }
    return s;
  }

  function timestamp() {
    const d = new Date();
    const p = (n) => String(n).padStart(2, '0');
    return d.getFullYear() + p(d.getMonth() + 1) + p(d.getDate()) +
           '_' + p(d.getHours()) + p(d.getMinutes()) + p(d.getSeconds());
  }

  class exportEstimationsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      try {
        // Prefer the filtered view bound to the table; fall back to the full set.
        const dpv = ($page.variables.estimationsDPV && $page.variables.estimationsDPV.instance) || null;
        let rows = await fetchAllRows(dpv);
        if (!rows.length) {
          rows = ($page.variables.allEstimations || []).slice();
        }

        if (!rows.length) {
          await Actions.fireNotificationEvent(context, {
            summary: 'Nothing to Export',
            message: 'There are no estimations to export.',
            type: 'warning',
            displayMode: 'transient'
          });
          return;
        }

        const lines = [];
        lines.push(EXPORT_COLUMNS.map((c) => csvCell(c.header)).join(','));
        rows.forEach((row) => {
          lines.push(EXPORT_COLUMNS.map((c) => {
            let val = row[c.field];
            if (c.field === 'status') { val = STATUS_LABELS[val] || val; }
            return csvCell(val);
          }).join(','));
        });

        // Prefix a UTF-8 BOM so Excel opens the file with the correct encoding.
        const csv = String.fromCharCode(0xFEFF) + lines.join('\r\n');
        const blob = new Blob([csv], { type: 'text/csv;charset=utf-8;' });
        const url = URL.createObjectURL(blob);
        const link = document.createElement('a');
        link.href = url;
        link.download = 'Project_Estimations_' + timestamp() + '.csv';
        document.body.appendChild(link);
        link.click();
        document.body.removeChild(link);
        setTimeout(() => { URL.revokeObjectURL(url); }, 1000);

        await Actions.fireNotificationEvent(context, {
          summary: 'Export Complete',
          message: 'Exported ' + rows.length + ' estimation' + (rows.length === 1 ? '' : 's') + ' to CSV.',
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Export Failed',
          message: (err && err.message) || 'Could not export the estimations.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return exportEstimationsChain;
});
