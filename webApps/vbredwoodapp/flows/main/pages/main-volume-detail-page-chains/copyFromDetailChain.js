/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class copyFromDetailChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var rateCardId = $page.variables.rateCardId;
      if (!rateCardId) return;

      try {
        document.getElementById('copyConfirmDialog').close();
      } catch (e) { /* noop */ }

      $page.variables.isFetching = true;

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_ratecard/copyRateCard',
          uriParams: { id: rateCardId },
          body: { actor: $application.variables.currentEmail || $application.variables.userName }
        });

        if (!response.ok) {
          throw new Error((response.body && response.body.error) || 'HTTP ' + response.status);
        }

        var newId = response.body && response.body.rateCardId;

        await Actions.fireNotificationEvent(context, {
          summary: 'Rate Card Copied',
          message: 'New Draft rate card created (ID: ' + newId + '). Opening it now...',
          type: 'confirmation',
          displayMode: 'transient'
        });

        await Actions.navigateToPage(context, {
          page: 'main-volume-detail',
          params: { rateCardId: newId }
        });
      } catch (err) {
        $page.variables.isFetching = false;
        await Actions.fireNotificationEvent(context, {
          summary: 'Copy Failed',
          message: err.message || 'Failed to copy rate card.',
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return copyFromDetailChain;
});
