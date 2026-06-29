/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  const MON = ['January','February','March','April','May','June',
               'July','August','September','October','November','December'];

  /**
   * Generate PDF — builds a clean, self-contained report of the SUBMITTED
   * timesheet (project header + per-resource hours) and opens the browser print
   * dialog ("Save as PDF"). Mirrors the Accrual Detail PDF export so the output
   * is full-width and not clipped like the on-screen grid.
   */
  class tsExportPdfChain extends ActionChain {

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
      var sym = v.tsCurrencySym || '';
      function money(n) { return sym + (Number(n) || 0).toLocaleString('en-US'); }
      function hrs(n) { return (n == null || n === '') ? '—' : String(n); }

      var rows = v.tsRows || [];
      var period = (v.tsMonth ? MON[v.tsMonth - 1] + ' ' : '') + (v.tsYear || '');

      var lineRows = rows.length
        ? rows.map(function (r) {
            return '<tr>' +
              '<td>' + esc(r.emp) + '</td>' +
              '<td>' + esc(r.role) + '</td>' +
              '<td class="num">' + money(r.rate_num) + '</td>' +
              '<td class="num">' + hrs(r.cap) + '</td>' +
              '<td class="num">' + hrs(r.leave) + '</td>' +
              '<td class="num">' + hrs(r.billable) + '</td>' +
              '<td class="num">' + hrs(r.nonbill) + '</td>' +
              '<td class="num">' + money((Number(r.billable) || 0) * (Number(r.rate_num) || 0)) + '</td>' +
            '</tr>';
          }).join('')
        : '<tr><td colspan="8" class="empty">No timesheet rows.</td></tr>';

      var title = 'Timesheet - ' + (v.selectedProjectName || 'Project') + (period ? ' - ' + period : '');

      var html =
'<!doctype html><html><head><meta charset="utf-8"><title>' + esc(title) + '</title>' +
'<style>' +
'  * { box-sizing: border-box; }' +
'  body { font-family: Arial, Helvetica, sans-serif; color: #1f2933; margin: 28px; font-size: 12px; }' +
'  h1 { font-size: 20px; margin: 0 0 2px; }' +
'  .sub { color: #6b7280; font-size: 12px; margin-bottom: 18px; }' +
'  h2 { font-size: 13px; text-transform: uppercase; letter-spacing: .05em; color: #52606d;' +
'       border-bottom: 2px solid #9a3324; padding-bottom: 4px; margin: 22px 0 10px; }' +
'  .kvgrid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 8px 18px; ' +
'            border: 1px solid #d7dce1; border-radius: 6px; padding: 12px 14px; margin-bottom: 6px; }' +
'  .kl { font-size: 10px; text-transform: uppercase; letter-spacing: .05em; color: #6b7280; }' +
'  .kvv { font-size: 12px; }' +
'  table.grid { width: 100%; border-collapse: collapse; font-size: 11px; margin-top: 4px; }' +
'  table.grid th, table.grid td { border: 1px solid #d7dce1; padding: 5px 7px; text-align: left;' +
'                                 vertical-align: top; word-break: break-word; }' +
'  table.grid th { background: #f3f4f6; font-size: 10px; text-transform: uppercase; letter-spacing: .03em; }' +
'  table.grid td.num, table.grid th.num { text-align: right; }' +
'  td.empty { text-align: center; color: #6b7280; }' +
'  .tot { margin-top: 10px; text-align: right; font-size: 13px; }' +
'  .tot strong { font-size: 15px; }' +
'  .note { font-size: 11px; color: #6b7280; margin: 6px 0 2px; }' +
'  .foot { margin-top: 24px; font-size: 10px; color: #9aa5b1; }' +
'  @media print { body { margin: 0; } }' +
'</style></head><body>' +
'<h1>Timesheet — ' + esc(v.selectedProjectName) + '</h1>' +
'<div class="sub">Revenue Accrual — ' + esc(period) + ' · Status: ' + esc(v.tsPeriodStatus || 'Submitted') + '</div>' +
'<h2>Project &amp; Employee Header</h2>' +
'<div class="kvgrid">' +
  kv('Project Name', v.selectedProjectName) + kv('Project ID', v.ts_projId) +
  kv('Client Name', v.ts_client) + kv('Opportunity Name', v.ts_opp) +
  kv('Revenue Model', v.ts_model) + kv('Currency', v.ts_currency) +
  kv('Project Start Date', v.ts_start) + kv('Project End Date', v.ts_end) +
'</div>' +
'<h2>Timesheet Hours</h2>' +
'<table class="grid"><thead><tr>' +
'<th>Employee</th><th>Client Role</th><th class="num">Bill Rate/hr</th><th class="num">Cap Hrs</th>' +
'<th class="num">Leave</th><th class="num">Billable Hrs</th><th class="num">Non-Billable Hrs</th><th class="num">Revenue</th>' +
'</tr></thead><tbody>' + lineRows + '</tbody></table>' +
'<div class="tot">Total Revenue:&nbsp;<strong>' + esc(v.tsTotalDisplay || money(0)) + '</strong></div>' +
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

  return tsExportPdfChain;
});
