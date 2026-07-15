/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadDetailPageChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;

      // Restore the "Back to Estimation" context when this rate card was opened from
      // an estimation's "+ Create". Kept in sessionStorage (not just a fromCaller
      // param) so the button survives page refreshes and sub-page round trips
      // (Role Catalogue, UOM Billable, etc.). Cleared when opening a rate card from
      // the list, creating a brand-new one, or returning to the estimation.
      if (!$page.variables.returnEstimationId) {
        try {
          var retStr = sessionStorage.getItem('rcReturnEstimation');
          if (retStr) {
            var ret = JSON.parse(retStr);
            if (ret && ret.id) {
              $page.variables.returnEstimationId     = ret.id;
              $page.variables.returnEstimationNumber = ret.number || '';
            }
          }
        } catch (e) { /* no-op */ }
      }

      try {
        await Actions.callChain(context, { chain: 'fetchLookupsChain' });

        var rcId = $page.variables.rateCardId;

        try {
          var draftStr = sessionStorage.getItem('rcDetailDraft');
          if (draftStr) {
            var draft = JSON.parse(draftStr);
            var draftMatchesNew      = !rcId && !draft.rateCardId;
            var draftMatchesExisting = rcId && draft.rateCardId && String(draft.rateCardId) === String(rcId);
            sessionStorage.removeItem('rcDetailDraft');
            if (draftMatchesNew || draftMatchesExisting) {
              $page.variables.headerRecord     = draft.headerRecord;
              $page.variables.linesArray       = draft.linesArray;
              $page.variables.linesADP.data    = draft.linesArray;
              $page.variables.uomChangeWarning = draft.uomChangeWarning || false;
              // Preserve the Volume "Labour Rates" tab data + active tab across navigation
              $page.variables.labourRatesData      = draft.labourRatesData || [];
              $page.variables.labourLinesADP.data  = draft.labourRatesData || [];
              if (draft.volumeActiveTab) { $page.variables.volumeActiveTab = draft.volumeActiveTab; }
              // Restore the Opportunity Name input mode — without this the page falls
              // back to the select-existing dropdown and a typed new-opportunity name
              // becomes invisible after a Role Catalogue / UOM Billable round trip.
              $page.variables.isNewOpp = !!draft.isNewOpp;
              if (draftMatchesExisting) {
                $page.variables.isEditMode = true;
                // canEdit defaults to true and is otherwise computed only in the
                // non-draft branch — recompute it here or a read-only viewer's
                // sub-page round trip would expose every edit/submit affordance.
                var dEmail = context.$application && context.$application.variables && context.$application.variables.currentEmail;
                var dRole  = context.$application && context.$application.variables && context.$application.variables.currentRole;
                $page.variables.canEdit = ((draft.headerRecord && draft.headerRecord.createdBy) === dEmail) || dRole === 'Admin';
              }
              try {
                var bDraft = sessionStorage.getItem('rcUomBillableDraft');
                if (bDraft) {
                  $page.variables.uomBillableEntries = JSON.parse(bDraft);
                } else if (rcId) {
                  // No billable-hours blob this session: re-fetch from the DB.
                  // Without this, entries stay [] after a Role Catalogue /
                  // Additional Info round trip, the hard-coded 160/8/40 fallbacks
                  // replace the real hours in Conv. Hrs / Bill Rate/Hr, and the
                  // next Save persists the wrong bill_rate_per_hour.
                  var billableResp = await Actions.callRest(context, {
                    endpoint: 'oc_ratecard/getUomBillableHours',
                    uriParams: { id: rcId }
                  });
                  if (billableResp.ok && billableResp.body && billableResp.body.items) {
                    $page.variables.uomBillableEntries = billableResp.body.items.map(function(e, idx) {
                      return { entryNo: idx + 1, country: e.country, billableHours: e.billable_hours };
                    });
                  }
                }
              } catch (e) { /* no-op */ }
              var draftLabour = Array.isArray(draft.labourRatesData) ? draft.labourRatesData : null;
              if (draftLabour) {
                // The draft's labour rows are the source of truth — they can hold
                // unsaved adds/edits/deletes that a DB fetch cannot see, so never
                // overwrite them from the DB here. Recompute the id counter (page
                // vars reset on re-entry) so the next added row cannot collide
                // with a restored one, and re-arm labourRatesLoaded so Save still
                // syncs these rows to the DB (the sync is skipped without it).
                $page.variables.labourIdCounter   = draftLabour.reduce(function(m, r) { return Math.max(m, Number(r.id) || 0); }, 0) + 1;
                $page.variables.labourRatesLoaded = !!draft.labourRatesLoaded || draftLabour.length > 0;
              } else if (rcId) {
                try {
                  var draftLabourResp = await fetch(
                    'https://ords-sit.rite.digital/ords/o2c_dev/oc/ratecards/' + rcId + '/labor-lines',
                    { credentials: 'include', headers: { 'Accept': 'application/json' } }
                  );
                  if (draftLabourResp.ok) {
                    var draftLabourBody = await draftLabourResp.json();
                    var draftLabourItems = (draftLabourBody && draftLabourBody.items) || [];
                    var draftLabourArr = draftLabourItems.map(function(item) {
                      var catName  = item.catalogue_role_name || item.role_name || '';
                      var catGrade = item.catalogue_band_grade || item.band_grade || '';
                      return {
                        id:              item.line_id,
                        lineId:          item.line_id,
                        roleCatalogueId: item.role_catalogue_id || null,
                        clientRole:      catName + (catGrade ? ' (' + catGrade + ')' : ''),
                        country:         item.country   || '',
                        uom:             item.uom       || '',
                        effStart:        item.effective_start_date || null,
                        effEnd:          item.effective_end_date   || null,
                        uomBillRate:     item.uom_bill_rate        || 0
                      };
                    });
                    var draftMaxId = draftLabourArr.reduce(function(m, it) { return Math.max(m, it.id || 0); }, 0);
                    $page.variables.labourRatesData     = draftLabourArr;
                    $page.variables.labourLinesADP.data = draftLabourArr;
                    $page.variables.labourIdCounter     = draftMaxId + 1;
                    $page.variables.labourRatesLoaded   = true;
                  }
                } catch (e) { /* non-fatal */ }
              }
              /* volumeActiveTab defaults to 'labourRates' — onValueChanged (which
                 normally loads the Client Role dropdown) does not fire for a
                 variable's initial/default value, only on a later actual change.
                 Call it directly so the dropdown is populated even when the user
                 never navigates away from the default tab. */
              await Actions.callChain(context, { chain: 'loadLabourRolesChain' });
              $page.variables.isFetching = false;
              return;
            }
          }
        } catch (e) { /* no-op */ }

        if (rcId) {
          $page.variables.isEditMode = true;

          var response = await Actions.callRest(context, {
            endpoint: 'oc_ratecard/getRateCardById',
            uriParams: { id: rcId }
          });

          if (!response.ok) {
            throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
          }

          var rc = response.body;

          $page.variables.headerRecord = {
            revenueModel:       rc.revenueModel || 'Volume',
            clientId:           rc.clientId,
            clientName:         rc.clientName,
            opportunityName:    rc.opportunityName || '',
            opportunityId:      rc.opportunityId ? Number(rc.opportunityId) : null,
            currencyCode:       rc.currencyCode,
            contractNumber:     rc.contractNumber || '',
            status:             rc.status,
            rateCardNumber:     rc.rateCardNumber,
            versionNo:          rc.versionNo,
            effectiveStartDate: rc.effectiveStartDate || null,
            effectiveEndDate:   rc.effectiveEndDate || null,
            uom:                rc.uom || null,
            estimatedRevenue:   rc.estimatedRevenue !== undefined ? rc.estimatedRevenue : null,
            contractStartDate:  rc.contractStartDate || null,
            contractEndDate:    rc.contractEndDate || null,
            createdBy:          rc.createdBy || ''
          };

          var currentEmail = context.$application && context.$application.variables && context.$application.variables.currentEmail;
          var currentRole  = context.$application && context.$application.variables && context.$application.variables.currentRole;
          $page.variables.canEdit = (rc.createdBy === currentEmail) || currentRole === 'Admin';

          var isTM         = (rc.revenueModel === 'Labor / T&M');
          var isMilestone  = (rc.revenueModel === 'Capacity' || rc.revenueModel === 'Milestone');
          var lines = rc.lines || [];
          var displayLines = [];
          for (var i = 0; i < lines.length; i++) {
            var ln = lines[i];
            displayLines.push({
              lineNo:             ln.lineNo,
              itemId:             isTM ? ln.roleCatalogueId : ln.itemId,
              itemName:           isTM ? (ln.roleName || '') : isMilestone ? (ln.milestoneName || '') : (ln.itemName || ''),
              unitId:             isTM ? null : ln.unitId,
              unitName:           isTM ? (ln.uom || '') : (ln.unitName || ''),
              country:            ln.country || null,
              location:           Array.isArray(ln.location) ? ln.location : (typeof ln.location === 'string' && ln.location ? ln.location.split(',').map(function(s) { return s.trim(); }) : []),
              signOffDefinition:  ln.signOffDefinition || '',
              impact:             ln.impact || '',
              rateType:           isTM ? 'Flat' : ln.rateType,
              rate:               isTM ? ln.uomBillRate : ln.rate,
              billRatePerHour:    ln.billRatePerHour || null,
              fixedAmount:        ln.fixedAmount,
              mbgApplicable:      ln.mbgApplicable || 'No',
              mbgAmount:          (rc.revenueModel === 'Volume' && ln.mbgApplicable !== 'Yes') ? 0 : ln.mbgAmount,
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
              effectiveEndDate:   isMilestone ? (ln.targetDate || null) : (ln.effectiveEndDate || null),
              percentOfTotal:     ln.percentOfTotal !== undefined ? ln.percentOfTotal : null,
              accrualStatus:      ln.accrualStatus || null,
              slabCount:          (ln.slabs || []).length,
              tierCount:          (ln.tiers || []).length,
              slabs:              ln.slabs || [],
              tiers:              (ln.tiers || []).map(function(t) {
                t.tierKey = t.direction + '-' + t.tierNo;
                return t;
              })
            });
          }

          try {
            /* Actions.callRest cannot reliably resolve this endpoint — same class of
               issue worked around for getPnl, saveEstimation, apply-discount,
               adjust-revenue/save, saveUomBillableHours elsewhere in this app. Without
               this fix, uomBillableEntries silently stays empty and every Bill Rate
               Per Hour / UOM Billable Hours column falls back to the hardcoded
               per-UOM default (160 for Monthly) even when the RC has a real,
               correctly-saved override in oc_rc_uom_billable. */
            var billableResp = await fetch(
              'https://ords-sit.rite.digital/ords/o2c_dev/oc/ratecards/' + rcId + '/billable-hours',
              { credentials: 'include', headers: { 'Accept': 'application/json' } }
            );
            if (billableResp.ok) {
              var billableBody = await billableResp.json();
              var billableItems = (billableBody && billableBody.items) || [];
              $page.variables.uomBillableEntries = billableItems.map(function(e, idx) {
                return { entryNo: idx + 1, country: e.country, billableHours: e.billable_hours };
              });
            }
          } catch (e) { /* non-fatal */ }

          $page.variables.linesArray    = displayLines;
          $page.variables.linesADP.data = displayLines;

          /* For Capacity/Milestone: always derive estimated_revenue from
             the loaded milestone lines so the header reflects the true sum,
             regardless of what the DB column currently holds. */
          if (rc.revenueModel === 'Capacity' || rc.revenueModel === 'Milestone') {
            var lineTotal = displayLines.reduce(function(sum, ln) {
              return sum + (Number(ln.fixedAmount) || 0);
            }, 0);
            $page.variables.headerRecord.estimatedRevenue = lineTotal;

            /* Spec 4.8 Billing Milestones reqs 2-4: fetch the linked Estimation's
               Gross Revenue + date range so the Milestones tab can show a live
               delta and validate Target Dates against the Estimation's dates. */
            try {
              var estRevResp = await fetch(
                'https://ords-sit.rite.digital/ords/o2c_dev/oc/ratecards/' + rcId + '/estimation-revenue',
                { credentials: 'include', headers: { 'Accept': 'application/json' } }
              );
              if (estRevResp.ok) {
                var estRevBody = await estRevResp.json();
                $page.variables.estimationRevenueInfo = {
                  linked:           !!estRevBody.linked,
                  estimationId:     estRevBody.estimationId || null,
                  estimationNumber: estRevBody.estimationNumber || '',
                  grossRevenue:     estRevBody.grossRevenue || 0,
                  startDate:        estRevBody.startDate || null,
                  endDate:          estRevBody.endDate || null
                };
              }
            } catch (e) { /* non-fatal */ }
          }

          $page.variables.isDirty       = false;
          setTimeout(function() { $page.variables.isDirty = false; }, 500);

          try {
            /* Module endpoint GET /oc/ratecards/:id/approvals — full trail, no
               25-row auto-REST cap (the old q-filter call truncated long trails). */
            var approvalsResp = await Actions.callRest(context, {
              endpoint: 'oc_ratecard/getRateCardApprovals',
              uriParams: { id: rcId }
            });
            if (approvalsResp.ok && approvalsResp.body && approvalsResp.body.items) {
              $page.variables.approvalsADP.data = approvalsResp.body.items;
            }
          } catch (appErr) {
            console.warn('Could not load approval history:', appErr.message);
          }

          try {
            var labourResp = await fetch(
              'https://ords-sit.rite.digital/ords/o2c_dev/oc/ratecards/' + rcId + '/labor-lines',
              { credentials: 'include', headers: { 'Accept': 'application/json' } }
            );
            if (labourResp.ok) {
              var labourBody = await labourResp.json();
              var labourItems = (labourBody && labourBody.items) || [];
              var labourArr = labourItems.map(function(item) {
                var catName  = item.catalogue_role_name || item.role_name || '';
                var catGrade = item.catalogue_band_grade || item.band_grade || '';
                return {
                  id:              item.line_id,
                  lineId:          item.line_id,
                  roleCatalogueId: item.role_catalogue_id || null,
                  clientRole:      catName + (catGrade ? ' (' + catGrade + ')' : ''),
                  country:         item.country   || '',
                  uom:             item.uom       || '',
                  effStart:        item.effective_start_date || null,
                  effEnd:          item.effective_end_date   || null,
                  uomBillRate:     item.uom_bill_rate        || 0
                };
              });
              var maxId = labourArr.reduce(function(m, it) { return Math.max(m, it.id || 0); }, 0);
              $page.variables.labourRatesData     = labourArr;
              $page.variables.labourLinesADP.data = labourArr;
              $page.variables.labourIdCounter     = maxId + 1;
              $page.variables.labourRatesLoaded   = true;
            }
          } catch (labErr) {
            console.warn('Could not load labour lines:', labErr.message);
          }

          /* volumeActiveTab defaults to 'labourRates' — onValueChanged (which
             normally loads the Client Role dropdown) does not fire for a
             variable's initial/default value, only on a later actual change.
             Call it directly so the dropdown is populated even when the user
             never navigates away from the default tab. */
          await Actions.callChain(context, { chain: 'loadLabourRolesChain' });
        }

        /* volumeActiveTab defaults to 'labourRates' — onValueChanged (which
           normally loads the Client Role dropdown) does not fire for a
           variable's initial/default value, only on a later actual change.
           Call it directly (covers both an existing rate card and a brand-new,
           unsaved one) so the dropdown is populated without the user having to
           navigate away from the default tab first. */
        await Actions.callChain(context, { chain: 'loadLabourRolesChain' });
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load rate card data.',
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadDetailPageChain;
});
