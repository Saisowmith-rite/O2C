/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadSnapshotChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId  = $page.variables.rateCardId;
      var histId = $page.variables.historyId;

      if (!rcId || !histId) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Missing context',
          message: 'No rate card or history id provided.',
          type: 'error',
          displayMode: 'transient'
        });
        return;
      }

      $page.variables.isFetching = true;

      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/getRateCardHistory',
          queryParams: { q: JSON.stringify({ rate_card_id: rcId }) }
        });

        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        var items = (resp.body && resp.body.items) || [];
        var row = null;
        for (var i = 0; i < items.length; i++) {
          if (items[i].history_id === histId) { row = items[i]; break; }
        }

        if (!row) {
          throw new Error('Version snapshot not found.');
        }

        var snap = row.snapshot_json;
        if (typeof snap === 'string') {
          try { snap = JSON.parse(snap); } catch (e) { snap = {}; }
        }
        snap = snap || {};

        $page.variables.versionNo  = row.version_no;
        $page.variables.archivedBy = row.created_by || '';
        $page.variables.archivedOn = row.created_on || '';

        $page.variables.headerRecord = {
          clientId:            snap.clientId            || null,
          clientName:          snap.clientName          || '',
          opportunityName:     snap.opportunityName     || '',
          opportunityId:       snap.opportunityId       || '',
          currencyCode:        snap.currencyCode        || '',
          contractNumber:      snap.contractNumber      || '',
          status:              snap.status              || '',
          rateCardNumber:      snap.rateCardNumber      || $page.variables.rateCardNumber || '',
          versionNo:           snap.versionNo           || row.version_no,
          effectiveStartDate:  snap.effectiveStartDate  || null,
          effectiveEndDate:    snap.effectiveEndDate    || null
        };

        var lines = snap.lines || [];
        var displayLines = [];
        for (var j = 0; j < lines.length; j++) {
          var ln = lines[j];
          displayLines.push({
            lineNo:             ln.lineNo,
            itemId:             ln.itemId,
            itemName:           ln.itemName,
            unitId:             ln.unitId,
            unitName:           ln.unitName,
            rateType:           ln.rateType,
            rate:               ln.rate,
            fixedAmount:        ln.fixedAmount,
            mbgApplicable:      ln.mbgApplicable      || 'No',
            mbgAmount:          ln.mbgAmount,
            deadbandApplicable: ln.deadbandApplicable || 'No',
            deadbandType:       ln.deadbandType,
            baselineVolume:     ln.baselineVolume,
            upsidePct:          ln.upsidePct,
            downsidePct:        ln.downsidePct,
            arcUnitRate:        ln.arcUnitRate,
            rrcUnitRate:        ln.rrcUnitRate,
            revenueCalcFrom:    ln.revenueCalcFrom,
            quarterlyAdhoc:     ln.quarterlyAdhoc || 'No',
            effectiveStartDate: ln.effectiveStartDate || null,
            effectiveEndDate:   ln.effectiveEndDate   || null,
            slabCount:          (ln.slabs || []).length,
            tierCount:          (ln.tiers || []).length,
            slabs:              ln.slabs || [],
            tiers:              (ln.tiers || []).map(function (t) {
              t.tierKey = t.direction + '-' + t.tierNo;
              return t;
            })
          });
        }

        $page.variables.linesArray   = displayLines;
        $page.variables.linesADP.data = displayLines;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load snapshot.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadSnapshotChain;
});
