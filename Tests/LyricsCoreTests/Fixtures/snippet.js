(function () { try {
  var v = document.querySelector('#movie_player video') || document.querySelector('video');
  var ms = navigator.mediaSession, m = ms && ms.metadata;
  var bar = document.querySelector('ytmusic-player-bar');
  var t = function (s) { var e = bar && bar.querySelector(s); return e ? (e.textContent || '').trim() : ''; };
  var mp = document.getElementById('movie_player');
  var pb = bar && bar.querySelector('#progress-bar');
  var n = function (a) { var x = pb ? parseFloat(pb.getAttribute(a)) : NaN; return isFinite(x) ? x : -1; };
  return JSON.stringify({ v: 1,
    title: (m && m.title) || t('.title'),
    artist: (m && m.artist) || '',
    album: (m && m.album) || '',
    byline: t('.byline'),
    dur: v && isFinite(v.duration) ? v.duration : 0,
    pos: v ? v.currentTime : 0,
    spos: n('aria-valuenow'),
    sdur: n('aria-valuemax'),
    playing: !!(v && !v.paused && !v.ended),
    ad: !!(mp && mp.classList.contains('ad-showing')) });
} catch (e) { return JSON.stringify({ v: 1, err: String(e).slice(0, 120) }); } })();
