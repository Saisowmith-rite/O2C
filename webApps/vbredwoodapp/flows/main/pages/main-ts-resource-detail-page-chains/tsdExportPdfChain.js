/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Generate PDF — builds a clean, self-contained report of this resource's
   * SUBMITTED day-level timesheet (resource header + per-day hours + totals) and
   * opens the browser print dialog ("Save as PDF"). Mirrors the monthly
   * Timesheet / Accrual Detail PDF exports.
   */
  class tsdExportPdfChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const v = $page.variables;

      function esc(s) {
        return String(s == null ? '' : s)
          .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
      }
      function kv(label, value) {
        return '<div class="kv"><div class="kl">' + esc(label) +
               '</div><div class="kvv">' + esc(value || '—') + '</div></div>';
      }
      function hrs(n) { return (n == null || n === '') ? '0' : String(n); }

      var lines = v.tsdLines || [];
      var lineRows = lines.length
        ? lines.map(function (r) {
            return '<tr>' +
              '<td>' + esc(r.entry_date) + '</td>' +
              '<td>' + esc(r.billing_status) + '</td>' +
              '<td class="num">' + hrs(r.billable_hours) + '</td>' +
              '<td class="num">' + hrs(r.non_billable_hours) + '</td>' +
              '<td class="num">' + hrs(r.leave) + '</td>' +
            '</tr>';
          }).join('')
        : '<tr><td colspan="5" class="empty">No timesheet hours for this range.</td></tr>';

      var title = 'Timesheet - ' + (v.employeeName || 'Resource') +
                  (v.tsdRangeLabel ? ' - ' + v.tsdRangeLabel : '');

      var html =
'<!doctype html><html><head><meta charset="utf-8"><title>' + esc(title) + '</title>' +
'<style>' +
'  * { box-sizing: border-box; }' +
'  body { font-family: Arial, Helvetica, sans-serif; color: #1f2933; margin: 28px; font-size: 12px; }' +
'  h1 { font-size: 20px; margin: 0 0 2px; }' +
'  .sub { color: #6b7280; font-size: 12px; margin-bottom: 18px; }' +
'  h2 { font-size: 13px; text-transform: uppercase; letter-spacing: .05em; color: #52606d;' +
'       border-bottom: 2px solid #9a3324; padding-bottom: 4px; margin: 22px 0 10px; }' +
'  .summary { display: flex; flex-wrap: wrap; gap: 10px; margin-bottom: 8px; }' +
'  .card { flex: 1; min-width: 130px; border: 1px solid #d7dce1; border-radius: 6px; padding: 8px 12px; }' +
'  .card .cl { font-size: 10px; text-transform: uppercase; letter-spacing: .05em; color: #6b7280; }' +
'  .card .cv { font-size: 15px; font-weight: 700; }' +
'  .cv.rev { color: #137333; }' +
'  .kvgrid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px 18px; ' +
'            border: 1px solid #d7dce1; border-radius: 6px; padding: 12px 14px; margin-bottom: 6px; }' +
'  .kl { font-size: 10px; text-transform: uppercase; letter-spacing: .05em; color: #6b7280; }' +
'  .kvv { font-size: 12px; }' +
'  table.grid { width: 100%; border-collapse: collapse; font-size: 11px; margin-top: 4px; }' +
'  table.grid th, table.grid td { border: 1px solid #d7dce1; padding: 5px 7px; text-align: left; vertical-align: top; }' +
'  table.grid th { background: #f3f4f6; font-size: 10px; text-transform: uppercase; letter-spacing: .03em; }' +
'  table.grid td.num, table.grid th.num { text-align: right; }' +
'  td.empty { text-align: center; color: #6b7280; }' +
'  .foot { margin-top: 24px; font-size: 10px; color: #9aa5b1; }' +
'  @media print { body { margin: 0; } }' +
'</style></head><body>' +
'<h1>Resource Timesheet — ' + esc(v.employeeName) + '</h1>' +
'<div class="sub">Revenue Accrual — ' + esc(v.tsdRangeLabel) + '</div>' +
'<div class="summary">' +
'  <div class="card"><div class="cl">Billable Hrs</div><div class="cv">' + esc(v.tsdTotBill) + '</div></div>' +
'  <div class="card"><div class="cl">Non-Billable Hrs</div><div class="cv">' + esc(v.tsdTotNonBill) + '</div></div>' +
'  <div class="card"><div class="cl">Leave Hrs</div><div class="cv">' + esc(v.tsdTotLeave) + '</div></div>' +
'  <div class="card"><div class="cl">Revenue</div><div class="cv rev">' + esc(v.tsdTotRevenue) + '</div></div>' +
'</div>' +
'<h2>Resource</h2>' +
'<div class="kvgrid">' +
  kv('Employee', v.employeeName) + kv('Client Role', v.clientRole) +
  kv('Billing Status', v.tsdResBillStatus) + kv('Project', v.projectName) +
  kv('Project Code', v.projectCode) + kv('Bill Rate/hr', (v.currencySym || '') + v.billRate) +
  kv('Currency', v.currency) + kv('Period', v.tsdRangeLabel) +
'</div>' +
'<h2>Timesheet Hours</h2>' +
'<table class="grid"><thead><tr>' +
'<th>Date</th><th>Billing Status</th><th class="num">Billable Hrs</th>' +
'<th class="num">Non-Billable Hrs</th><th class="num">Leave Hrs</th>' +
'</tr></thead><tbody>' + lineRows + '</tbody></table>' +
'<div class="foot">Generated from Opportunity To Cash — ' + esc(title) + '</div>' +
'</body></html>';

      var w = window.open('', '_blank');
      if (!w) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Pop-up blocked',
          message: 'Allow pop-ups for this site to generate the timesheet PDF.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      w.document.open();
      w.document.write(html);
      w.document.close();
      setTimeout(function () { try { w.focus(); w.print(); } catch (e) { /* user can print manually */ } }, 300);
    }
  }

  return tsdExportPdfChain;
});
