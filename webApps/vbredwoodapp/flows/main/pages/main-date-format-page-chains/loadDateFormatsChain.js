/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class loadDateFormatsChain extends ActionChain {

    async run(context) {
      const { $page } = context;

      $page.variables.isFetching = true;
      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_lov/getDateFormats'
        });

        if (!response.ok) {
          throw new Error('HTTP ' + response.status);
        }

        var formats = response.body.items || [];
        $page.variables.allDateFormats   = formats;
        $page.variables.dateFormatsADP.data = formats;

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: 'Failed to load date formats: ' + (err.message || ''),
          type: 'error',
          displayMode: 'transient'
        });
      } finally {
        $page.variables.isFetching = false;
      }
    }
  }

  return loadDateFormatsChain;
});
