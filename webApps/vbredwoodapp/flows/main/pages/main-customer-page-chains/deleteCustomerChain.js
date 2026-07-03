/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class deleteCustomerChain extends ActionChain {

    async run(context, { customerId } = {}) {
      const { $page } = context;

      if (!customerId) return;

      var actor        = (context.$application && context.$application.variables &&
                          context.$application.variables.currentEmail) || 'VBCS_USER';
      var customers    = $page.variables.allCustomers || [];
      var custRow      = customers.find(function(c) { return c.customer_id === customerId; });
      var customerName = custRow ? custRow.customer_name : String(customerId);
      var oldValue     = custRow
        ? 'Name: ' + custRow.customer_name + ' | Group: ' + (custRow.group_name || custRow.group_id) + ' | Status: ' + custRow.status
        : String(customerId);

      try {
        const response = await Actions.callRest(context, {
          endpoint: 'oc_masters/deleteCustomer',
          uriParams: { customer_id: customerId }
        });

        if (response.ok || response.status === 204) {

          // Audit: Deleted
          try {
            await Actions.callRest(context, {
              endpoint: 'oc_masters/createCustomerAudit',
              body: {
                entityType:  'Customer',
                entityId:    customerId,
                entityName:  customerName,
                action:      'Deleted',
                oldValue:    oldValue,
                newValue:    null,
                performedBy: actor
              }
            });
          } catch (e) { console.warn('[audit] Failed to log customer delete:', e); }

          await Actions.fireNotificationEvent(context, {
            summary: 'Success', message: 'Customer deleted.',
            type: 'confirmation', displayMode: 'transient'
          });

          await Actions.callChain(context, { chain: 'fetchCustomersChain' });
          await Actions.callChain(context, { chain: 'fetchCustomerNamesChain' });
          await Actions.callChain(context, { chain: 'fetchCustomerAuditChain' });

        } else {
          var errMsg = 'Failed to delete customer.';
          try {
            var errBody = await response.json();
            var bodyText = (errBody.message || errBody.error || '').toLowerCase();
            if (bodyText.indexOf('child record found') !== -1 || bodyText.indexOf('ora-02292') !== -1) {
              errMsg = 'Cannot delete: this customer has associated rate cards. Remove all rate cards first.';
            } else if (errBody.message) {
              errMsg = errBody.message;
            }
          } catch (e) { /* ignore parse error, use default message */ }
          await Actions.fireNotificationEvent(context, {
            summary: 'Cannot Delete', message: errMsg,
            type: 'warning', displayMode: 'transient'
          });
        }
      } catch (err) {
        await Actions.fireNotificationEvent(context, {
          summary: 'Error', message: err.message || 'Failed to delete customer.',
          type: 'error', displayMode: 'transient'
        });
      }
    }
  }

  return deleteCustomerChain;
});
