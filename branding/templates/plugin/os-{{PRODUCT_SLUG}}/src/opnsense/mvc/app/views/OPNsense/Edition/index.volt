{#
 # Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
 # All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
 #
 # Edition overview: security score, checklist and one-click security profiles.
 #}

<style>
  .ed-head { display: flex; gap: 18px; align-items: center; padding: 18px 20px; }
  .ed-head img { width: 56px; height: 56px; flex: none; }
  .ed-head h1 { font-size: 24px; margin: 0 0 4px; }
  .ed-head p { margin: 0; color: #5a6472; }
  .ed-score { margin-left: auto; text-align: right; min-width: 180px; }
  .ed-score strong { font-size: 36px; line-height: 1; display: block; }
  .ed-score .progress { margin: 8px 0 0; height: 10px; }
  .ed-check td { vertical-align: middle !important; }
  .ed-check .fa { font-size: 18px; }
  .ed-check .ed-new { color: var(--brand-primary, {{COLOR_PRIMARY}}); }
  #updates, #tasks, #features { scroll-margin-top: 70px; }
  .ed-profiles { display: grid; grid-template-columns: repeat(auto-fill, minmax(230px, 1fr)); gap: 16px; padding: 16px; }
  .ed-profile { border: 1px solid #dfe3ea; border-radius: 8px; padding: 16px; display: flex; flex-direction: column; gap: 8px; }
  .ed-profile.active { border-color: var(--brand-primary, #1F5EFF); box-shadow: 0 0 0 2px var(--brand-primary, #1F5EFF) inset; }
  .ed-profile h3 { margin: 0; font-size: 18px; }
  .ed-profile p { margin: 0; color: #5a6472; flex: 1; }
  .ed-profile small { color: #5a6472; }
  .ed-steps { margin: 0; padding: 12px 20px; list-style: none; }
  .ed-steps li { padding: 4px 0; }
  .ed-foot { padding: 12px 20px; color: #5a6472; }
  .ed-tasks { display: grid; grid-template-columns: repeat(auto-fill, minmax(210px, 1fr)); gap: 12px; padding: 16px; }
  .ed-task { display: flex; gap: 12px; align-items: flex-start; border: 1px solid #dfe3ea; border-radius: 8px; padding: 12px 14px; color: inherit !important; text-decoration: none !important; }
  .ed-task:hover, .ed-task:focus { border-color: var(--brand-primary, #1F5EFF); background: rgba(31, 94, 255, 0.04); }
  .ed-task .fa { font-size: 22px; color: var(--brand-primary, #1F5EFF); width: 26px; text-align: center; margin-top: 2px; }
  .ed-task strong { display: block; }
  .ed-task span { color: #5a6472; font-size: 12px; }
  .ed-ftabs { padding: 12px 20px 0; margin: 0; }
  .ed-features { display: grid; grid-template-columns: repeat(auto-fill, minmax(260px, 1fr)); gap: 12px; padding: 16px; }
  .ed-feature { border: 1px solid #dfe3ea; border-radius: 8px; padding: 12px 14px; display: flex; flex-direction: column; gap: 6px; }
  .ed-feature h4 { margin: 0; font-size: 15px; display: flex; gap: 8px; align-items: center; }
  .ed-feature h4 .label { margin-left: auto; font-size: 11px; }
  .ed-feature p { margin: 0; color: #5a6472; flex: 1; }
  .ed-feature .btn { align-self: flex-start; }
</style>

<script>
$(document).ready(function () {
    let pollTimer = null;

    function statusIcon(ok) {
        return ok
            ? $('<i class="fa fa-check-circle text-success" aria-hidden="true"></i>')
            : $('<i class="fa fa-exclamation-triangle text-warning" aria-hidden="true"></i>');
    }

    function render(data) {
        if (!data || !data.product) {
            $('#ed_error').text('{{ lang._('Could not read the security status.') }}').show();
            return;
        }
        const p = data.product;
        document.title = p.name + ' | ' + document.title.split('|').pop().trim();
        $('#ed_name').text(p.name);
        $('#ed_tagline').text(p.tagline);
        if (data.icon) { $('#ed_icon').attr('src', data.icon).show(); }
        $('#ed_score').text(data.score + '%');
        const bar = $('#ed_bar').css('width', data.score + '%').attr('aria-valuenow', data.score)
            .removeClass('progress-bar-success progress-bar-warning progress-bar-danger');
        bar.addClass(data.score >= 85 ? 'progress-bar-success' : (data.score >= 60 ? 'progress-bar-warning' : 'progress-bar-danger'));

        const tbody = $('#ed_checks').empty();
        data.checks.forEach(function (c) {
            const tr = $('<tr/>');
            tr.append($('<td style="width:36px"/>').append(statusIcon(c.ok)));
            tr.append($('<td/>').append($('<strong/>').text(c.title)).append($('<br/>'))
                .append($('<span class="text-muted"/>').text(c.detail)));
            const fix = $('<a class="btn btn-xs"/>').attr('href', c.link)
                .addClass(c.ok ? 'btn-default' : 'btn-primary')
                .text(c.ok ? '{{ lang._('Review') }}' : '{{ lang._('Fix') }}');
            tr.append($('<td style="width:90px;text-align:right"/>').append(fix));
            tbody.append(tr);
        });

        const grid = $('#ed_profiles').empty();
        const active = data.applied ? data.applied.profile : null;
        data.profiles.forEach(function (pr) {
            const card = $('<div class="ed-profile"/>').toggleClass('active', pr.id === active);
            const title = $('<h3/>').text(pr.name);
            if (pr.id === active) {
                title.append(' ').append($('<span class="label label-primary"/>').text('{{ lang._('Active') }}'));
            }
            card.append(title);
            card.append($('<p/>').text(pr.summary));
            card.append($('<small/>').text(pr.rulesets + ' {{ lang._('IPS rule sets') }} · ' + pr.dnsbl + ' {{ lang._('DNS blocklists') }}'));
            const btn = $('<button type="button" class="btn btn-primary"/>')
                .text(pr.id === active ? '{{ lang._('Apply again') }}' : '{{ lang._('Apply') }}')
                .on('click', function () { confirmApply(pr); });
            card.append(btn);
            grid.append(card);
        });

        renderFeatures(data.features || []);

        $('#ed_version').text(p.version + ' · ' + p.hostname);   // version already names the OPNsense release
        $('#ed_site').attr('href', p.site_url).toggle(!!p.site_url);
        $('#ed_github').attr('href', p.github_url).toggle(!!p.github_url);
        $('#ed_company').attr('href', p.company_url).text(p.company).toggle(!!p.company);
    }

    let allFeatures = [];
    let featureGroup = 'protect';

    function renderFeatures(list) {
        if (list) { allFeatures = list; }
        $('#ed_ftabs li').removeClass('active');
        $('#ed_ftabs a[data-group="' + featureGroup + '"]').parent().addClass('active');
        const grid = $('#ed_features').empty();
        allFeatures.filter(function (f) { return f.group === featureGroup; }).forEach(function (f) {
            const card = $('<div class="ed-feature"/>');
            const h = $('<h4/>').text(f.name);
            let badge;
            if (!f.installed) {
                badge = $('<span class="label label-default"/>').text('{{ lang._('Not installed') }}');
            } else if (f.on === true) {
                badge = $('<span class="label label-success"/>').text('{{ lang._('On') }}');
            } else if (f.on === false) {
                badge = $('<span class="label label-warning"/>').text('{{ lang._('Off') }}');
            } else {
                badge = $('<span class="label label-info"/>').text('{{ lang._('Ready to set up') }}');
            }
            h.append(badge);
            card.append(h).append($('<p/>').text(f.purpose));
            const btn = $('<a class="btn btn-xs"/>')
                .attr('href', f.installed ? f.link : '/ui/core/firmware#plugins')
                .addClass(f.installed ? 'btn-primary' : 'btn-default')
                .text(f.installed ? '{{ lang._('Open') }}' : '{{ lang._('Install') }}');
            card.append(btn);
            grid.append(card);
        });
    }

    $('#ed_ftabs a').on('click', function (e) {
        e.preventDefault();
        featureGroup = $(this).data('group');
        renderFeatures(null);
    });

    function loadStatus() {
        ajaxGet('/api/edition/overview/status', {}, function (data) { render(data); });
    }

    function renderProgress(pg) {
        const box = $('#ed_progress');
        if (!pg || pg.state === 'idle') { box.hide(); return; }
        box.show();
        const list = $('#ed_steps').empty();
        (pg.steps || []).forEach(function (s) {
            const icon = s.status === 'ok' ? 'fa-check text-success'
                : (s.status === 'running' ? 'fa-spinner fa-pulse'
                : (s.status === 'warning' ? 'fa-exclamation-triangle text-warning' : 'fa-times text-danger'));
            list.append($('<li/>').append($('<i class="fa fa-fw" aria-hidden="true"/>').addClass(icon))
                .append(' ').append($('<strong/>').text(s.step))
                .append(s.detail ? $('<span class="text-muted"/>').text(' - ' + s.detail) : ''));
        });
        $('#ed_progress_title').text(pg.state === 'running'
            ? '{{ lang._('Applying security profile...') }}'
            : (pg.message || ''));
        $('#ed_profiles button').prop('disabled', pg.state === 'running');
        if (pg.state === 'running') {
            if (!pollTimer) { pollTimer = setInterval(loadProgress, 3000); }
        } else if (pollTimer) {
            clearInterval(pollTimer);
            pollTimer = null;
            loadStatus();
        }
    }

    function loadProgress() {
        ajaxGet('/api/edition/overview/progress', {}, function (data) { renderProgress(data); });
    }

    function confirmApply(pr) {
        BootstrapDialog.show({
            type: BootstrapDialog.TYPE_PRIMARY,
            title: '{{ lang._('Apply profile') }}: ' + pr.name,
            message: $('<div/>').append($('<p/>').text(pr.summary)).append($('<p/>').text(
                '{{ lang._('This enables intrusion prevention on WAN, DNS filtering and CrowdSec with the settings of this profile. Rule downloads need a working internet connection and can take a few minutes. Network traffic on WAN may pause briefly while Suricata starts.') }}')),
            buttons: [{
                label: '{{ lang._('Cancel') }}',
                action: function (dlg) { dlg.close(); }
            }, {
                label: '{{ lang._('Apply profile') }}',
                cssClass: 'btn-primary',
                action: function (dlg) {
                    dlg.close();
                    ajaxCall('/api/edition/overview/apply/' + encodeURIComponent(pr.id), {}, function (data) {
                        if (data && data.status === 'ok') {
                            renderProgress({state: 'running', steps: [], message: ''});
                            setTimeout(loadProgress, 1500);
                        } else {
                            BootstrapDialog.alert((data && data.message) || '{{ lang._('The profile could not be started.') }}');
                        }
                    });
                }
            }]
        });
    }

    /* --- Updates: this edition first, then OPNsense; each is skipped when it has nothing new --- */

    const upd = {own: null, core: null};

    function updRow(part, kind, text) {
        const icon = {busy: 'fa-spinner fa-pulse', ok: 'fa-check-circle text-success', available: 'fa-arrow-circle-up ed-new',
            error: 'fa-exclamation-triangle text-warning'}[kind];
        $('#ed_up_' + part + '_icon').attr('class', 'fa ' + icon);
        $('#ed_up_' + part).text(text);
    }

    function updButton(text, enabled) { $('#ed_up_btn').text(text).prop('disabled', !enabled); }

    /* The log and messages come from the update servers: always shown as plain text. */
    function plain(html) { return $('<div/>').html($.parseHTML(String(html || ''), document, false)).text(); }

    function get(url) { return $.ajax({url: url, dataType: 'json', cache: false, timeout: 30000}); }
    function post(url) { return $.ajax({url: url, type: 'POST', dataType: 'json', contentType: 'application/json', data: '{}', timeout: 90000}); }
    function sleep(ms) { return new Promise(function (r) { setTimeout(r, ms); }); }

    /* After a restart the web GUI asks for a login again. */
    async function loginShown() {
        try { return (await $.ajax({url: '/', dataType: 'text', cache: false, timeout: 5000})).indexOf('usernamefld') !== -1; } catch (e) { return false; }
    }

    function reopen() {
        sessionStorage.setItem('ed_updated', '1');   // check again after the login
        location.href = '/ui/edition/?updated#updates';
    }

    /*
     * Waits until OPNsense's updater is finished. It replaces the web GUI on the way, which
     * then answers with errors or not at all for several minutes: keep asking, like OPNsense does.
     */
    async function waitCore(showLog) {
        let lost = 0;
        for (;;) {
            await sleep(2000);
            let d = null;
            try { d = await get('/api/core/firmware/upgradestatus'); } catch (e) { /* counted below */ }
            if (d && (d.status === 'done' || d.status === 'reboot' || d.status === 'running')) {
                if (lost >= 5) { updRow('core', 'busy', '{{ lang._('Installing. Do not switch the firewall off.') }}'); }
                lost = 0;
                if (showLog && d.log) {
                    const box = $('#ed_up_log').show().text(plain(d.log))[0];
                    box.scrollTop = box.scrollHeight;
                }
                if (d.status !== 'running') { return d.status; }
                continue;
            }
            lost++;
            if (!showLog && lost > 90) { throw new Error('no answer'); }
            if (showLog && lost >= 5) {
                updRow('core', 'busy', '{{ lang._('The web interface itself is being updated. This can take several minutes. Do not switch the firewall off.') }}');
                if (await loginShown()) { return 'login'; }
            }
        }
    }

    async function checkOwn() {
        updRow('own', 'busy', '{{ lang._('Checking...') }}');
        try {
            upd.own = await post('/api/edition/update/check');
        } catch (e) {
            upd.own = {status: 'error', message: '{{ lang._('The check failed.') }}'};
        }
        const d = upd.own;
        updRow('own', d.status === 'update' ? 'available' : (d.status === 'none' ? 'ok' : 'error'),
            (d.message || '') + (d.status === 'update' && d.notes ? ' ' + d.notes : ''));
    }

    async function checkCore() {
        updRow('core', 'busy', '{{ lang._('Checking...') }}');
        try {
            await post('/api/core/firmware/check');
            await waitCore(false);
            upd.core = await get('/api/core/firmware/status');
        } catch (e) {
            upd.core = {status: 'error', status_msg: '{{ lang._('The check failed.') }}'};
        }
        const d = upd.core;
        if (d.status === 'upgrade') {
            updRow('core', 'available', '{{ lang._('A new major version is available. Read the notes and start it on the Details page.') }}');
        } else {
            updRow('core', d.status === 'update' ? 'available' : (d.status === 'none' ? 'ok' : 'error'),
                d.status === 'none' ? '{{ lang._('Up to date.') }}' : plain(d.status_msg));
        }
    }

    async function checkAll() {
        updButton('{{ lang._('Checking...') }}', false);
        $('#ed_up_log').hide();
        await Promise.all([checkOwn(), checkCore()]);
        const any = upd.own.status === 'update' || upd.core.status === 'update';
        updButton(any ? '{{ lang._('Update now') }}' : '{{ lang._('Check for updates') }}', true);
    }

    async function installOwn() {
        updRow('own', 'busy', '{{ lang._('Installing...') }}');
        await post('/api/edition/update/install');
        const end = Date.now() + 10 * 60 * 1000;
        while (Date.now() < end) {
            await sleep(1500);
            let d = {};
            try { d = await get('/api/edition/update/progress'); } catch (e) { /* the backend restarts at the end */ }
            if (d.state === 'done') { updRow('own', 'ok', d.message); return true; }
            if (d.state === 'error') { updRow('own', 'error', d.message); return false; }
            if (d.state === 'running') { updRow('own', 'busy', d.message); }
        }
        updRow('own', 'error', '{{ lang._('The installation did not finish. Check again later.') }}');
        return false;
    }

    async function waitReboot() {
        updRow('core', 'busy', '{{ lang._('The firewall is restarting. This page reloads by itself.') }}');
        await sleep(45000);
        for (;;) {
            try { await $.ajax({url: '/', timeout: 2500, cache: false}); break; } catch (e) { await sleep(2500); }
        }
        reopen();
    }

    async function installAll() {
        updButton('{{ lang._('Updating...') }}', false);
        let ownOk = true;
        let ownDone = false;
        try {
            if (upd.own.status === 'update') { ownOk = await installOwn(); ownDone = ownOk; }
            /* OPNsense updates hold security fixes: install them even if the first part failed. */
            if (upd.core.status === 'update') {
                updRow('core', 'busy', '{{ lang._('Installing. Do not switch the firewall off.') }}');
                await post('/api/core/firmware/update');
                const end = await waitCore(true);
                if (end === 'reboot') { await waitReboot(); return; }
                if (end === 'login') { reopen(); return; }
                await checkCore();
            }
        } catch (e) {
            updRow('core', 'error', e.message || '{{ lang._('The update could not be started.') }}');
            updButton('{{ lang._('Check for updates') }}', true);
            return;
        }
        if (ownDone && upd.core.status === 'none') { await sleep(2500); sessionStorage.setItem('ed_updated', '1'); location.reload(); return; }
        updButton('{{ lang._('Check for updates') }}', true);
    }

    $('#ed_up_btn').on('click', function () {
        const own = upd.own && upd.own.status === 'update';
        const core = upd.core && upd.core.status === 'update';
        if (!own && !core) { checkAll(); return; }
        const list = $('<ul/>');
        if (own) { list.append($('<li/>').text('{{PRODUCT_NAME}} ' + upd.own.latest)); }
        if (core) { list.append($('<li/>').text('{{ lang._('OPNsense, plugins and system') }}')); }
        const msg = $('<div/>').append($('<p/>').text('{{ lang._('These updates will be installed:') }}')).append(list)
            .append($('<p/>').text('{{ lang._('Download a backup of your settings first.') }} ')
                .append($('<a href="/diag_backup.php" target="_blank" rel="noopener"/>').text('{{ lang._('Backups') }}')));
        if (core && String(upd.core.status_reboot) === '1') {
            msg.append($('<p/>').append($('<strong/>').text('{{ lang._('The firewall restarts by itself afterwards. The internet connection stops for a few minutes.') }}')));
        }
        BootstrapDialog.show({
            type: BootstrapDialog.TYPE_PRIMARY,
            title: '{{ lang._('Install updates') }}',
            message: msg,
            buttons: [{
                label: '{{ lang._('Cancel') }}',
                action: function (dlg) { dlg.close(); }
            }, {
                label: '{{ lang._('Update now') }}',
                cssClass: 'btn-primary',
                action: function (dlg) { dlg.close(); installAll(); }
            }]
        });
    });

    if (sessionStorage.getItem('ed_updated')) {
        sessionStorage.removeItem('ed_updated');
        checkAll();
    }

    loadStatus();
    loadProgress();
});
</script>

<div id="ed_error" class="alert alert-danger" role="alert" style="display:none"></div>

<section class="content-box __mb">
  <div class="ed-head">
    <img id="ed_icon" alt="" style="display:none">
    <div>
      <h1 id="ed_name">{{ lang._('Overview') }}</h1>
      <p id="ed_tagline"></p>
    </div>
    <div class="ed-score">
      <span class="text-muted">{{ lang._('Security score') }}</span>
      <strong id="ed_score">-</strong>
      <div class="progress"><div id="ed_bar" class="progress-bar" role="progressbar" aria-valuemin="0" aria-valuemax="100" style="width:0%"></div></div>
    </div>
  </div>
</section>

<section id="ed_progress" class="content-box __mb" style="display:none">
  <h2 id="ed_progress_title" style="font-size:18px;margin:0;padding:14px 20px 0"></h2>
  <ul id="ed_steps" class="ed-steps"></ul>
</section>

<section id="updates" class="content-box __mb">
  <h2 style="font-size:18px;margin:0;padding:14px 20px 0">{{ lang._('Updates') }}</h2>
  <p class="text-muted" style="padding:6px 20px 0;margin:0">{{ lang._('One button for everything. Parts without a new version are skipped.') }}</p>
  <table class="table ed-check" style="margin:8px 0 0">
    <tbody>
      <tr><td style="width:36px"><i id="ed_up_own_icon" class="fa fa-circle-o text-muted" aria-hidden="true"></i></td>
        <td><strong>{{PRODUCT_NAME}}</strong><br><span id="ed_up_own" class="text-muted">{{ lang._('Not checked yet') }}</span></td></tr>
      <tr><td style="width:36px"><i id="ed_up_core_icon" class="fa fa-circle-o text-muted" aria-hidden="true"></i></td>
        <td><strong>{{ lang._('OPNsense, plugins and system') }}</strong><br><span id="ed_up_core" class="text-muted">{{ lang._('Not checked yet') }}</span></td></tr>
    </tbody>
  </table>
  <div style="padding:12px 20px 16px">
    <button id="ed_up_btn" type="button" class="btn btn-primary">{{ lang._('Check for updates') }}</button>
    <a href="/ui/core/firmware#updates" class="btn btn-default">{{ lang._('Details') }}</a>
    <pre id="ed_up_log" style="display:none;max-height:220px;overflow:auto;margin:12px 0 0"></pre>
  </div>
</section>

<section id="tasks" class="content-box __mb">
  <h2 style="font-size:18px;margin:0;padding:14px 20px 0">{{ lang._('Quick setup') }}</h2>
  <p class="text-muted" style="padding:6px 20px 0;margin:0">{{ lang._('The most common jobs, one click away. Each opens the right settings page.') }}</p>
  <div class="ed-tasks">
    <a class="ed-task" href="/ui/core/initial_setup"><i class="fa fa-magic" aria-hidden="true"></i><div><strong>{{ lang._('Setup wizard') }}</strong><span>{{ lang._('Internet connection, LAN address, time zone') }}</span></div></a>
    <a class="ed-task" href="/ui/firewall/filter"><i class="fa fa-check-square-o" aria-hidden="true"></i><div><strong>{{ lang._('Allow or block traffic') }}</strong><span>{{ lang._('Firewall rules') }}</span></div></a>
    <a class="ed-task" href="/ui/firewall/d_nat"><i class="fa fa-exchange" aria-hidden="true"></i><div><strong>{{ lang._('Open a port to a server') }}</strong><span>{{ lang._('Port forwarding (destination NAT)') }}</span></div></a>
    <a class="ed-task" href="/ui/unbound/dnsbl/index"><i class="fa fa-ban" aria-hidden="true"></i><div><strong>{{ lang._('Block websites') }}</strong><span>{{ lang._('Malware, ads and adult content lists') }}</span></div></a>
    <a class="ed-task" href="/ui/wireguard/general#instances"><i class="fa fa-user-secret" aria-hidden="true"></i><div><strong>{{ lang._('VPN for staff') }}</strong><span>{{ lang._('WireGuard remote access') }}</span></div></a>
    <a class="ed-task" href="/ui/ipsec/connections"><i class="fa fa-building" aria-hidden="true"></i><div><strong>{{ lang._('Connect another office') }}</strong><span>{{ lang._('IPsec site-to-site VPN') }}</span></div></a>
    <a class="ed-task" href="/ui/interfaces/vlan"><i class="fa fa-sitemap" aria-hidden="true"></i><div><strong>{{ lang._('Separate a network') }}</strong><span>{{ lang._('VLANs for guests, cameras, IoT') }}</span></div></a>
    <a class="ed-task" href="/ui/captiveportal"><i class="fa fa-wifi" aria-hidden="true"></i><div><strong>{{ lang._('Guest Wi-Fi portal') }}</strong><span>{{ lang._('Login page and vouchers') }}</span></div></a>
    <a class="ed-task" href="/ui/routing/gateway_groups"><i class="fa fa-random" aria-hidden="true"></i><div><strong>{{ lang._('Second internet line') }}</strong><span>{{ lang._('Multi-WAN failover') }}</span></div></a>
    <a class="ed-task" href="/ui/auth/user"><i class="fa fa-users" aria-hidden="true"></i><div><strong>{{ lang._('Users and passwords') }}</strong><span>{{ lang._('Admin accounts and VPN users') }}</span></div></a>
    <a class="ed-task" href="/diag_backup.php"><i class="fa fa-floppy-o" aria-hidden="true"></i><div><strong>{{ lang._('Back up settings') }}</strong><span>{{ lang._('Download or schedule off-box backups') }}</span></div></a>
    <a class="ed-task" href="#updates"><i class="fa fa-refresh" aria-hidden="true"></i><div><strong>{{ lang._('Check for updates') }}</strong><span>{{ lang._('{{PRODUCT_NAME}} and OPNsense together') }}</span></div></a>
  </div>
</section>

<section class="content-box __mb">
  <h2 style="font-size:18px;margin:0;padding:14px 20px 0">{{ lang._('Security checklist') }}</h2>
  <table class="table table-striped ed-check" style="margin:8px 0 0">
    <tbody id="ed_checks"></tbody>
  </table>
</section>

<section class="content-box __mb">
  <h2 style="font-size:18px;margin:0;padding:14px 20px 0">{{ lang._('Security profiles') }}</h2>
  <p class="text-muted" style="padding:6px 20px 0;margin:0">{{ lang._('One click sets up intrusion prevention, DNS filtering and community blocklists together. You can fine-tune everything afterwards on the regular pages.') }}</p>
  <div id="ed_profiles" class="ed-profiles"></div>
</section>

<section id="features" class="content-box __mb">
  <h2 style="font-size:18px;margin:0;padding:14px 20px 0">{{ lang._('Features') }}</h2>
  <p class="text-muted" style="padding:6px 20px 0;margin:0">{{ lang._('Everything this firewall can do, in plain words. Plugins stay off until you set them up.') }}</p>
  <ul id="ed_ftabs" class="nav nav-tabs ed-ftabs" role="tablist">
    <li class="active"><a href="#" data-group="protect">{{ lang._('Protect') }}</a></li>
    <li><a href="#" data-group="connect">{{ lang._('Connect and VPN') }}</a></li>
    <li><a href="#" data-group="network">{{ lang._('Network and routing') }}</a></li>
    <li><a href="#" data-group="monitor">{{ lang._('Monitor') }}</a></li>
    <li><a href="#" data-group="maintain">{{ lang._('Maintain') }}</a></li>
  </ul>
  <div id="ed_features" class="ed-features"></div>
</section>

<div class="ed-foot">
  <span id="ed_version"></span> ·
  <a id="ed_site" target="_blank" rel="noopener noreferrer">{{ lang._('Website') }}</a> ·
  <a id="ed_github" target="_blank" rel="noopener noreferrer">{{ lang._('Source code') }}</a> ·
  <a id="ed_company" target="_blank" rel="noopener noreferrer"></a>
</div>
