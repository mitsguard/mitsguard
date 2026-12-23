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
  .ed-profiles { display: grid; grid-template-columns: repeat(auto-fill, minmax(230px, 1fr)); gap: 16px; padding: 16px; }
  .ed-profile { border: 1px solid #dfe3ea; border-radius: 8px; padding: 16px; display: flex; flex-direction: column; gap: 8px; }
  .ed-profile.active { border-color: var(--brand-primary, #1F5EFF); box-shadow: 0 0 0 2px var(--brand-primary, #1F5EFF) inset; }
  .ed-profile h3 { margin: 0; font-size: 18px; }
  .ed-profile p { margin: 0; color: #5a6472; flex: 1; }
  .ed-profile small { color: #5a6472; }
  .ed-steps { margin: 0; padding: 12px 20px; list-style: none; }
  .ed-steps li { padding: 4px 0; }
  .ed-foot { padding: 12px 20px; color: #5a6472; }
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

        $('#ed_version').text(p.version + ' · ' + p.opnsense + ' · ' + p.hostname);
        $('#ed_site').attr('href', p.site_url).toggle(!!p.site_url);
        $('#ed_github').attr('href', p.github_url).toggle(!!p.github_url);
        $('#ed_company').attr('href', p.company_url).text(p.company).toggle(!!p.company);
    }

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

<div class="ed-foot">
  <span id="ed_version"></span> ·
  <a id="ed_site" target="_blank" rel="noopener noreferrer">{{ lang._('Website') }}</a> ·
  <a id="ed_github" target="_blank" rel="noopener noreferrer">{{ lang._('Source code') }}</a> ·
  <a id="ed_company" target="_blank" rel="noopener noreferrer"></a>
</div>
