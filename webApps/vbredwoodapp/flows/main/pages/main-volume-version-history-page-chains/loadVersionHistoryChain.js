/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadVersionHistoryChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      var rcId = $page.variables.rateCardId;
      if (!rcId) {
        $page.variables.historyADP.data = [];
        return;
      }

      $page.variables.isFetching = true;

      try {
        var resp = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/getRateCardHistory',
          uriParams: { id: rcId }
        });

        if (!resp.ok) {
          throw new Error((resp.body && resp.body.error) || 'HTTP ' + resp.status);
        }

        var body = resp.body;
        if (typeof body === 'string') {
          try { body = JSON.parse(body); } catch (e) { body = {}; }
        }
        var items = (body && body.items) || [];

        var enriched = items.map(function (row) {
          var snap = row.snapshot_json;
          if (typeof snap === 'string') {
            try { snap = JSON.parse(snap); } catch (e) { snap = {}; }
          }
          snap = snap || {};

          return Object.assign({}, row, {
            client_name:      snap.clientName      || '',
            opportunity_name: snap.opportunityName || '',
            currency_code:    snap.currencyCode    || '',
            status:           snap.status          || '',
            line_count:       (snap.lines || []).length
          });
        });

        enriched.sort(function (a, b) { return (b.version_no || 0) - (a.version_no || 0); });

        $page.variables.historyADP.data = enriched;
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: err.message || 'Failed to load version history.',
          type: 'error',
          displayMode: 'transient'
        });
        $page.variables.historyADP.data = [];
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadVersionHistoryChain;
});
