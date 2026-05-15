/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class setActiveFormatChain extends ActionChain {

    async run(context) {
      const { $page, $application } = context;

      var formatId = $page.variables.pendingFormatId;
      if (!formatId) return;

      var updatedBy = $application.variables.currentEmail || $application.variables.userName || 'SYSTEM';

      try {
        var response = await Actions.callRest(context, {
          endpoint: 'oc_lov/activateDateFormat',
          uriParams: { format_id: formatId },
          body: { updated_by: updatedBy }
        });

        if (!response.ok) {
          throw new Error('HTTP ' + response.status);
        }

        // Reload the list to reflect new active state
        var listResponse = await Actions.callRest(context, {
          endpoint: 'oc_lov/getDateFormats'
        });

        if (listResponse.ok) {
          var formats = listResponse.body.items || [];
          $page.variables.allDateFormats      = formats;
          $page.variables.dateFormatsADP.data = formats;

          // Update app-level variable and switch JET locale
          var active = formats.find(function(f) { return f.is_active === 'Y'; });
          if (active) {
            $application.variables.appDateFormat  = active.format_key;
            $application.variables.appDateDisplay = active.format_display;
            try {
              await new Promise(function(resolve) {
                var localeMap = { 'dd/MM/yyyy': 'en-GB', 'yyyy-MM-dd': 'sv-SE', 'dd-MMM-yyyy': 'en-GB' };
                var locale = localeMap[active.format_key] || 'en-US';
                require(['ojs/ojconfig'], function(Config) { Config.setLocale(locale, resolve); });
              });
            } catch (e) { /* locale change failed, non-fatal */ }
          }
        }

        await Actions.fireNotificationEvent(context, {
          summary: 'Success',
          message: 'Date format set to ' + $page.variables.pendingFormatDisplay + '. Please refresh the page for all date fields to update.',
          type: 'confirmation',
          displayMode: 'transient'
        });

      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error',
          message: 'Failed to update date format: ' + (err.message || ''),
          type: 'error',
          displayMode: 'transient'
        });
      }
    }
  }

  return setActiveFormatChain;
});
