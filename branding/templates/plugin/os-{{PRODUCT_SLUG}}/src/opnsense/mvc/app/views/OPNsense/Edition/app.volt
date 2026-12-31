{#
 # Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 # All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 #
 # Start page of the edition's own interface. The pages are in the theme directory (build/app).
 #}
<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow">
<title>{{PRODUCT_NAME}}</title>
<link rel="icon" href="{{ cache_safe('/ui/themes/{{PRODUCT_SLUG}}/build/images/favicon.png') }}">
<link rel="stylesheet" href="{{ assets ~ 'app.css' ~ stamp }}">
</head>
<body>
<noscript>{{PRODUCT_NAME}} needs JavaScript.</noscript>
<script>const BOOT = {{ boot }};</script>
<script src="{{ assets ~ 'app.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'dashboard.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'ui.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'setup.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'policy.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'network.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'access.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'vpn.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'security.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'logs.js' ~ stamp }}"></script>
<script src="{{ assets ~ 'system.js' ~ stamp }}"></script>
<script>go();</script>
</body>
</html>
