/* Copyright (c) 2025, Oracle and/or its affiliates */

define(['vb/action/actionChain'], (ActionChain) => {
  'use strict';

  class buildUsersSmartFilterOptionsChain extends ActionChain {

    async run(context) {
      const { $page } = context;
      const items = $page.variables.allUsers || [];

      var seenNames = {}, seenEmails = {}, seenDates = {};
      var fullNames = [], emails = [], createdOns = [];

      for (var i = 0; i < items.length; i++) {
        var fn = items[i].full_name;
        if (fn && !seenNames[fn]) {
          seenNames[fn] = true;
          fullNames.push({ value: fn, label: fn });
        }
        var em = items[i].email;
        if (em && !seenEmails[em]) {
          seenEmails[em] = true;
          emails.push({ value: em, label: em });
        }
        var co = items[i].created_on;
        if (co && !seenDates[co]) {
          seenDates[co] = true;
          createdOns.push({ value: co, label: co });
        }
      }

      fullNames.sort(function(a, b) { return a.label.localeCompare(b.label); });
      emails.sort(function(a, b) { return a.label.localeCompare(b.label); });
      createdOns.sort(function(a, b) { return a.label.localeCompare(b.label); });

      $page.variables.fullNameOptionsADP.data = fullNames;
      $page.variables.emailOptionsADP.data = emails;
      $page.variables.createdOnOptionsADP.data = createdOns;
    }
  }

  return buildUsersSmartFilterOptionsChain;
});
