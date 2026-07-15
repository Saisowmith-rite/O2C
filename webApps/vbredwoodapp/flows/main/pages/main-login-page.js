/* Copyright (c) 2025, Oracle and/or its affiliates */

define([], () => {
  'use strict';

  var BASE_URL = 'https://ords-sit.rite.digital/ords/o2c_dev';

  var PageModule = {

    initEnterKey: function () {
      if (window.__loginKeyHandler) {
        document.removeEventListener('keydown', window.__loginKeyHandler);
      }
      window.__loginKeyHandler = function (e) {
        if (e.key === 'Enter') {
          var btn = document.getElementById('btnSignIn');
          if (btn && !btn.disabled) { btn.click(); }
        }
      };
      document.addEventListener('keydown', window.__loginKeyHandler);
    },

    loginUser: async function (email, password) {
      var resp = await fetch(BASE_URL + '/oc/auth/login', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ email: email, password: password })
      });

      var data = await resp.json();

      if (!resp.ok) {
        throw new Error(data.error || 'Login failed');
      }

      return data;
    }
  };

  return PageModule;
});
