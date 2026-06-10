/* Copyright (c) 2026, Oracle and/or its affiliates */

define(['vb/action/actionChain', 'vb/action/actions'], (ActionChain, Actions) => {
  'use strict';

  class fixSubtitleChain extends ActionChain {

    async run(context) {
      // VB Studio's design-time cache overrides the static page-subtitle attribute.
      // Set it directly on the JET custom element after the page has rendered.
      var attempt = 0;
      var interval = setInterval(function () {
        var el = document.getElementById('o2cHome');
        if (el) {
          el.pageSubtitle = 'Opportunity to Cash Platform Overview';
          clearInterval(interval);
        } else if (++attempt > 20) {
          clearInterval(interval);
        }
      }, 50);
    }
  }

  return fixSubtitleChain;
});
