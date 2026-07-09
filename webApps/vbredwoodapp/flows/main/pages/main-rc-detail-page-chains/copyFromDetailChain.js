/* Copyright (c) 2026, Oracle and/or its affiliates */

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

        var body = response.body;
        if (typeof body === 'string') {
          try { body = JSON.parse(body); } catch(e) {}
        }

        if (!response.ok) {
          throw new Error((body && body.error) || 'HTTP ' + response.status);
        }

        var newId = (body && (body.rateCardId || body.id)) || null;

        await Actions.fireNotificationEvent(context, {
          summary: 'Rate Card Copied',
          message: 'New Draft rate card created' + (newId ? ' (ID: ' + newId + '). Opening it now...' : '.'),
          type: 'confirmation',
          displayMode: 'transient'
        });

        if (newId) {
          /* navigateToPage to the current page is a no-op in VB (the router
             never re-enters main-rc-detail), so switch the page to the new
             rate card and reload in place. */
          $page.variables.rateCardId = newId;
          await Actions.callChain(context, { chain: 'loadDetailPageChain' });
        } else {
          /* Copy succeeded but the response carried no ID — go to the list
             instead of loading the detail page with an undefined ID. */
          $page.variables.isFetching = false;
          await Actions.navigateToPage(context, { page: 'main-rate-cards' });
        }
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
