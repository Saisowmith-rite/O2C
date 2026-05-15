/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadCalcDetailChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var calcId = $page.variables.calcId;

      if (!calcId) return;

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/getRevenueCalcById',
          uriParams: { id: calcId }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var result = response.body;

        // Format ISO dates (YYYY-MM-DD) to display format (DD-Mon-YYYY)
        var monthAbbr = ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
        function fmtDate(iso) {
          if (!iso) return '';
          var parts = iso.split('-');
          if (parts.length !== 3) return iso;
          var mIdx = parseInt(parts[1], 10) - 1;
          return parts[2] + '-' + (monthAbbr[mIdx] || parts[1]) + '-' + parts[0];
        }

        // Populate header
        $page.variables.calcRecord = {
          calcId:             result.calc_id            || calcId,
          calcNumber:         result.calc_number        || '',
          customerId:         result.customer_id        || null,
          customerName:       result.customer_name      || '',
          projectId:          result.project_id         || null,
          projectNumber:      result.project_number     || '',
          projectName:        result.project_name       || '',
          rateCardId:         result.rate_card_id       || null,
          periodFrom:         fmtDate(result.periodFrom),
          periodTo:           fmtDate(result.periodTo),
          currencyCode:       result.currency_code      || '',
          totalCalcRevenue:   result.total_calc_revenue != null ? result.total_calc_revenue : null,
          totalFinalBilling:  result.total_final_billing != null ? result.total_final_billing : null,
          status:             result.status             || 'Draft',
          createdBy:          result.created_by         || '',
          createdOn:          result.created_on         || '',
          rejectionReason:    result.rejection_reason   || ''
        };

        // Populate lines
        var lines = result.lines || [];
        lines.sort(function(a, b) { return (a.line_no || 0) - (b.line_no || 0); });

        var mapped = lines.map(function(l) {
          return {
            lineId:            l.line_id,
            rateCardLineId:    l.rate_card_line_id,
            lineNo:            l.line_no,
            itemName:          l.item_name           || '',
            unitName:          l.unit_name           || '',
            rateType:          l.rate_type           || '',
            baselineVolume:    l.baseline_volume     != null ? l.baseline_volume : null,
            upperBoundary:     l.upper_boundary      != null ? l.upper_boundary : null,
            lowerBoundary:     l.lower_boundary      != null ? l.lower_boundary : null,
            accruedVolume:     l.accrued_volume      != null ? l.accrued_volume : 0,
            calculatedRevenue: l.calculated_revenue  != null ? l.calculated_revenue : null,
            finalBillingAmount:l.final_billing_amount != null ? l.final_billing_amount : null,
            mbgOverrideFlag:   l.mbg_override_flag   || 'N',
            zoneLabel:         l.zone_label          || '',
            breakdownJson:     l.breakdown_json      || '',
            correctionAmount:  l.correction_amount   != null ? l.correction_amount : null,
            holdFlag:          l.hold_flag           || 'N'
          };
        });

        $page.variables.linesArray = mapped;
        $page.variables.linesADP.data = mapped;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load calculation details.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadCalcDetailChain;
});
