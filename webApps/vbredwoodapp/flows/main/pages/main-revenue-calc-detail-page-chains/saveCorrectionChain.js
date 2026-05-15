/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class saveCorrectionChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      var calcId = $page.variables.calcRecord.calcId;
      var lineId = $page.variables.correctionLineId;
      var amount = $page.variables.correctionAmount;
      var comments = $page.variables.correctionComments;

      if (!calcId || !lineId) return;

      if (amount == null || amount === '') {
        await Actions.fireNotificationEvent(context, {
          summary: 'Validation',
          message: 'Please enter a correction amount.',
          type: 'warning',
          displayMode: 'transient'
        });
        return;
      }

      // Close dialog
      document.getElementById('correctionDialog').close();

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/correctCalcLine',
          uriParams: { id: calcId, line_id: lineId },
          body: {
            actor: 'VBCS_USER',
            correctionAmount: amount,
            comments: comments || ''
          }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Correction applied successfully.',
          type: 'confirmation',
          displayMode: 'transient'
        });

        // Reload detail to get updated values
        var detResp = await Actions.callRest(context, {
          endpoint: 'oc_revenuecalc/getRevenueCalcById',
          uriParams: { id: calcId }
        });

        if (detResp.ok) {
          var detail = detResp.body;

          $page.variables.calcRecord.totalCalcRevenue  = detail.total_calc_revenue != null ? detail.total_calc_revenue : null;
          $page.variables.calcRecord.totalFinalBilling = detail.total_final_billing != null ? detail.total_final_billing : null;

          var lines = detail.lines || [];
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
        }

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to apply correction.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return saveCorrectionChain;
});
