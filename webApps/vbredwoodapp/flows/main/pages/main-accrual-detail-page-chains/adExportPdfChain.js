/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  /**
   * Export as PDF — builds a clean, self-contained report from the loaded
   * accrual data and prints THAT (not the on-screen scrollable grid, which
   * clips columns). Opens a new window with full-width report tables and inline
   * styles, then triggers the browser print dialog ("Save as PDF").
   */
  class adExportPdfChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      function esc(s) {
        return String(s == null ? '' : s)
          .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;');
      }
      function kv(label, value) {
        return '<div class="kv"><div class="kl">' + esc(label) +
               '</div><div class="kvv">' + esc(value || '—') + '</div></div>';
      }

      const v = $page.variables;
      const lines = v.ad_lines || [];
      const versions = v.ad_versions || [];

      const lineRows = lines.length
        ? lines.map(function (r) {
            return '<tr>' +
              '<td>' + esc(r.emp_id) + '</td>' +
              '<td>' + esc(r.emp) + '</td>' +
              '<td>' + esc(r.role) + '</td>' +
              '<td>' + esc(r.country) + '</td>' +
              '<td>' + esc(r.cap_type) + '</td>' +
              '<td class="num">' + esc(r.cap_hrs) + '</td>' +
              '<td class="num">' + esc(r.total_ts) + '</td>' +
              '<td class="num">' + esc(r.billable) + '</td>' +
              '<td class="num">' + esc(r.nonbill) + '</td>' +
              '<td class="num">' + esc(r.rate_disp) + '</td>' +
              '<td class="num">' + esc(r.calc_rev) + '</td>' +
            '</tr>';
          }).join('')
        : '<tr><td colspan="11" class="empty">No resource lines.</td></tr>';

      const verRows = versions.length
        ? versions.map(function (r) {
            return '<tr>' +
              '<td class="num">' + esc(r.version_no) + '</td>' +
              '<td>' + esc(r.action) + '</td>' +
              '<td>' + esc(r.status) + '</td>' +
              '<td class="num">' + esc(r.revenue_disp) + '</td>' +
              '<td class="num">' + esc(r.resources) + '</td>' +
              '<td>' + esc(r.action_by) + '</td>' +
              '<td>' + esc(r.action_on_disp) + '</td>' +
            '</tr>';
          }).join('')
        : '';

      const versionBlock = versions.length
        ? '<h2>Version History</h2>' +
          '<table class="grid"><thead><tr>' +
          '<th>Version</th><th>Action</th><th>Status</th><th>Calculated Revenue</th>' +
          '<th>Resources</th><th>By</th><th>When</th>' +
          '</tr></thead><tbody>' + verRows + '</tbody></table>'
        : '';

      const title = 'Accrual - ' + (v.ad_projName || 'Project') +
                    (v.ad_month ? ' - ' + v.ad_month : '');

      const html =
'<!doctype html><html><head><meta charset="utf-8"><title>' + esc(title) + '</title>' +
'<style>' +
'  * { box-sizing: border-box; }' +
'  body { font-family: Arial, Helvetica, sans-serif; color: #1f2933; margin: 28px; font-size: 12px; }' +
'  h1 { font-size: 20px; margin: 0 0 2px; }' +
'  .sub { color: #6b7280; font-size: 12px; margin-bottom: 18px; }' +
'  h2 { font-size: 13px; text-transform: uppercase; letter-spacing: .05em; color: #52606d;' +
'       border-bottom: 2px solid #9a3324; padding-bottom: 4px; margin: 22px 0 10px; }' +
'  .summary { display: flex; flex-wrap: wrap; gap: 10px; margin-bottom: 8px; }' +
'  .card { flex: 1; min-width: 150px; border: 1px solid #d7dce1; border-radius: 6px; padding: 8px 12px; }' +
'  .card .cl { font-size: 10px; text-transform: uppercase; letter-spacing: .05em; color: #6b7280; }' +
'  .card .cv { font-size: 15px; font-weight: 700; }' +
'  .cv.rev { color: #137333; }' +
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
'  .note { font-size: 11px; color: #6b7280; margin: 6px 0 2px; }' +
'  .foot { margin-top: 24px; font-size: 10px; color: #9aa5b1; }' +
'  @media print { body { margin: 0; } }' +
'</style></head><body>' +
'<h1>Accrual Detail — ' + esc(v.ad_projName) + '</h1>' +
'<div class="sub">Revenue Accrual — confirm revenue for the period</div>' +
'<div class="summary">' +
'  <div class="card"><div class="cl">Revenue Model</div><div class="cv">' + esc(v.ad_model) + '</div></div>' +
'  <div class="card"><div class="cl">Calculated Revenue</div><div class="cv rev">' + esc(v.ad_calcRev) + '</div></div>' +
'  <div class="card"><div class="cl">Milestone Revenue</div><div class="cv">' + esc(v.ad_milestoneRev) + '</div></div>' +
'  <div class="card"><div class="cl">Total Resources</div><div class="cv">' + esc(v.ad_resources) + '</div></div>' +
'</div>' +
'<h2>Project Information</h2>' +
'<div class="kvgrid">' +
  kv('Project Name', v.ad_projName) + kv('Project Number', v.ad_projNum) +
  kv('Contract Number', v.ad_contract) + kv('Opportunity Name', v.ad_opp) +
  kv('Customer Name', v.ad_client) + kv('Functional Currency', v.ad_currency) +
  kv('Month', v.ad_month) + kv('Status', v.ad_status) +
'</div>' +
'<h2>Resource Lines — ' + esc(v.ad_model) + '</h2>' +
'<div class="note">Revenue = Billable Hours × Bill Rate/hr. Non-billable hours are excluded.</div>' +
'<table class="grid"><thead><tr>' +
'<th>Emp ID</th><th>Employee Name</th><th>Client Role</th><th>Country</th><th>Cap Type</th>' +
'<th class="num">Cap Hrs</th><th class="num">Total TS Hrs</th><th class="num">Billable</th>' +
'<th class="num">Non-Billable</th><th class="num">Bill Rate/hr</th><th class="num">Calculated Revenue</th>' +
'</tr></thead><tbody>' + lineRows + '</tbody></table>' +
versionBlock +
'<div class="foot">Generated from Opportunity To Cash — ' + esc(title) + '</div>' +
'</body></html>';

      const w = window.open('', '_blank');
      if (!w) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Pop-up blocked',
          message: 'Allow pop-ups for this site to export the accrual as PDF.',
          type: 'warning', displayMode: 'transient'
        });
        return;
      }
      w.document.open();
      w.document.write(html);
      w.document.close();
      // Let the new document lay out, then open the print dialog.
      setTimeout(function () { try { w.focus(); w.print(); } catch (e) { /* user can print manually */ } }, 300);
    }
  }

  return adExportPdfChain;
});
