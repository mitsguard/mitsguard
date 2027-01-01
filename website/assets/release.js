// Shows the latest release number, date and direct download links from GitHub.
// If GitHub can't be reached, the page keeps its plain "latest release" link.
(function () {
  var box = document.getElementById('release');
  var repo = 'https://github.com/mitsguard/mitsguard/';
  if (!box || !window.fetch) return;

  fetch('https://api.github.com/repos/mitsguard/mitsguard/releases/latest')
    .then(function (res) { if (!res.ok) throw new Error(res.status); return res.json(); })
    .then(function (rel) {
      if (!rel.tag_name) return;
      var link = document.createElement('a');
      link.href = repo + 'releases/tag/' + encodeURIComponent(rel.tag_name);
      link.textContent = 'Version ' + rel.tag_name.replace(/^v/i, '');
      box.textContent = '';
      box.appendChild(link);
      var date = new Date(rel.published_at);
      if (!isNaN(date)) {
        box.appendChild(document.createTextNode(' \u00b7 released ' +
          date.toLocaleDateString('en-GB', { day: 'numeric', month: 'long', year: 'numeric' })));
      }
      document.querySelectorAll('code[data-ext]').forEach(function (code) {
        var file = (rel.assets || []).find(function (a) { return a.name.endsWith(code.dataset.ext); });
        if (!file || file.browser_download_url.indexOf(repo) !== 0) return;
        var a = document.createElement('a');
        a.href = file.browser_download_url;
        a.className = 'get';
        a.setAttribute('aria-label', 'Download ' + file.name);
        code.replaceWith(a);
        a.appendChild(code);
        var size = document.createElement('small');
        size.textContent = Math.round(file.size / 1048576) + ' MB';
        a.after(size);
      });
    })
    .catch(function () {});
})();
