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
