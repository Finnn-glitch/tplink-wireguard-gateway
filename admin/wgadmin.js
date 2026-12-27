/* WireGuard controllers for the TP-Link admin SPA. Loaded after settings.min.js.*/
(function () {
  var S = window.Settings || (window.Settings = {});
  var API = '/cgi-bin/wg';
  var poll = null;

  function api(action, body) {
    var o = {};
    if (body != null) {
      o.method = 'POST';
      o.headers = { 'Content-Type': 'application/x-www-form-urlencoded' };
      o.body = body;
    }
    return fetch(API + '?action=' + action, o);
  }
  function getStatus() { return api('status').then(function (r) { return r.json(); }); }
  function fmtBytes(n) { n = +n || 0; var u = ['B', 'KB', 'MB', 'GB', 'TB'], i = 0; while (n >= 1024 && i < 4) { n /= 1024; i++; } return n.toFixed(i ? 1 : 0) + ' ' + u[i]; }
  function fmtAgo(s) { if (s < 0) return 'never'; if (s < 60) return s + 's ago'; if (s < 3600) return Math.floor(s / 60) + 'm ago'; return Math.floor(s / 3600) + 'h ago'; }

  function renderStatus(s) {
    $('#wgState').text(s.connected ? 'Connected' : (s.up ? 'Enabled — handshaking…' : 'Disabled'));
    $('#wgEndpoint').text(s.endpoint || '—');
    $('#wgHandshake').text(fmtAgo(s.handshake_seconds_ago));
    $('#wgRx').text(fmtBytes(s.rx_bytes));
    $('#wgTx').text(fmtBytes(s.tx_bytes));
    $('#wgToggle').text(s.up ? 'Disable' : 'Enable').data('up', !!s.up);
  }

  S.wireguardStatus = {
    onLoad: function () {
      var tick = function () { getStatus().then(renderStatus).catch(function () {}); };
      tick(); poll = setInterval(tick, 4000);
      $('#wgToggle').on('click', function () {
        var up = $(this).data('up'); var btn = $(this); btn.prop('disabled', true);
        api(up ? 'down' : 'up', 'action=' + (up ? 'down' : 'up'))
          .then(function (r) { return r.json(); })
          .then(renderStatus)
          .then(function () { btn.prop('disabled', false); })
          .catch(function () { btn.prop('disabled', false); });
      });
    },
    onLeave: function () { if (poll) { clearInterval(poll); poll = null; } }
  };

  S.wireguardSettings = {
    onLoad: function () {
      // Build the switches with the correct initial position (initState).
      var build = function (ipv4, kill) {
        $('#wgIpv4').switchButton({ initState: !!ipv4 });
        $('#wgKill').switchButton({ initState: !!kill });
        $('#wgSwitches').css('visibility', 'visible');
      };
      getStatus().then(function (s) { build(s.ipv4_only, s.killswitch); })
                 .catch(function () { build(false, false); });
      $('#wgSaveSettings').on('click', function () {
        var body = 'action=save&ipv4_only=' + ($('#wgIpv4').switchButton('checked') ? 1 : 0) +
                   '&killswitch=' + ($('#wgKill').switchButton('checked') ? 1 : 0);
        $('#wgSettingsMsg').text('Saving…');
        api('save', body).then(function (r) { return r.json(); })
          .then(function () { $('#wgSettingsMsg').text('Saved'); })
          .catch(function () { $('#wgSettingsMsg').text('Error'); });
      });
    },
    onLeave: function () {}
  };

  S.wireguardConfig = {
    onLoad: function () {
      api('getconfig').then(function (r) { return r.text(); }).then(function (t) {
        if (t && t.trim()) $('#wgConfig').val(t);
      }).catch(function () {});
      $('#wgSave').on('click', function () {
        var cfg = $('#wgConfig').val().trim();
        if (!cfg) { $('#wgConfigMsg').text('Paste a config first'); return; }
        var b64 = encodeURIComponent(btoa(unescape(encodeURIComponent(cfg))));
        $('#wgConfigMsg').text('Saving…');
        api('save', 'action=save&config_b64=' + b64).then(function (r) { return r.json(); })
          .then(function () { $('#wgConfigMsg').text('Saved'); })
          .catch(function () { $('#wgConfigMsg').text('Error'); });
      });
    },
    onLeave: function () {}
  };
})();
