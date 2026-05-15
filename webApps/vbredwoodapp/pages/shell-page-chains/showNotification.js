define([
  'vb/action/actionChain',
  'vb/action/actions',
  'vb/action/actionUtils',
], (
  ActionChain,
  Actions,
  ActionUtils
) => {
  'use strict';

  class showNotification extends ActionChain {

    /**
     * @param {Object} context
     */
  async run(context, { eventPayload = {} }) {
      const { $application, $flow, $page } = context;
 
      await Actions.fireDataProviderEvent(context, {
        target: $page.variables.messagesADP,
        add: {
          data: [eventPayload],
        },
      });
    }
 
  }

  return showNotification;
});
