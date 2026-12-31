/*
 * {{PRODUCT_NAME}} theme script, loaded by OPNsense on the login page and on
 * every MVC page (see get_themed_filename('/js/theme.js') in core).
 * Generated from branding/brand.env - edit the template, not this file.
 *
 * Shows "{{PRODUCT_NAME}}" instead of "OPNsense" in the browser tab title,
 * e.g. "Login | {{PRODUCT_NAME}}". No core file is modified, so firmware
 * updates keep working. The page footer keeps the OPNsense credit on purpose.
 */
(function () {
    'use strict';

    /* Inside the edition's own interface (/ui/edition/app) this page is shown without
     * OPNsense's menu, because that interface has its own. */
    try {
        if (window.top !== window && window.parent.location.pathname.indexOf('/ui/edition/app') === 0) {
            document.documentElement.classList.add('ed-embedded');
            document.addEventListener('DOMContentLoaded', function () {
                /* the session ended: show the login page in the whole window */
                if (document.getElementById('usernamefld')) {
                    window.top.location.reload();
                }
            });
        }
    } catch (e) { /* another site's frame: leave the page alone */ }

    /* OPNsense's start page and first setup wizard: open the edition's own interface, for users
     * who may see it. */
    try {
        if (window.top === window &&
            ['/', '/index.php', '/ui/core/dashboard', '/ui/core/initial_setup'].indexOf(location.pathname) >= 0 &&
            location.search === '') {
            document.addEventListener('DOMContentLoaded', function () {
                if (document.getElementById('usernamefld')) {
                    return;     /* login page */
                }
                fetch('/ui/edition/app', { credentials: 'same-origin' }).then(function (r) {
                    if (r.ok && new URL(r.url).pathname === '/ui/edition/app') {
                        location.replace('/ui/edition/app');
                    }
                }).catch(function () { /* stay on this page */ });
            });
        }
    } catch (e) { /* stay on this page */ }

    var NAME = '{{PRODUCT_NAME}}';

    function fixTitle() {
        var t = document.title;
        if (t && /\bOPNsense\b/.test(t)) {
            document.title = t.replace(/\bOPNsense\b/g, NAME);
        }
    }

    function start() {
        fixTitle();
        var el = document.querySelector('title');
        if (el && window.MutationObserver) {
            new MutationObserver(fixTitle).observe(el, { childList: true, characterData: true, subtree: true });
        }
    }

    fixTitle();
    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', start);
    } else {
        start();
    }
})();
