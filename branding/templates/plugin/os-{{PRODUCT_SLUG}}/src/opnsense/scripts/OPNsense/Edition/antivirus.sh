#!/bin/sh
#
# Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
# All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
#
# ClamAV cannot start before its virus list is there, and nothing starts it afterwards.
# This waits for the first download and then starts the scanner. Runs in the background.

PATH=/sbin:/bin:/usr/sbin:/usr/bin:/usr/local/sbin:/usr/local/bin
export PATH
PIDFILE=/var/run/edition-antivirus.pid
DB=/var/db/clamav

[ "$1" = wait ] || exec daemon -f -p $PIDFILE "$0" wait

enabled() { grep -q 'clamav_clamd_enable="YES"' /etc/rc.conf.d/clamav_clamd 2>/dev/null; }
have() { [ -f $DB/$1.cvd ] || [ -f $DB/$1.cld ]; }

n=0
while [ $n -lt 720 ]; do
	enabled || exit 0
	if have main && have daily; then
		/usr/local/etc/rc.d/clamav_clamd status >/dev/null 2>&1 || /usr/local/etc/rc.d/clamav_clamd start >/dev/null 2>&1
		# the web scanner looks for ClamAV only when it starts
		if grep -q 'c_icap_enable="YES"' /etc/rc.conf.d/c_icap 2>/dev/null; then
			configctl cicap restart >/dev/null 2>&1
		fi
		exit 0
	fi
	n=$((n + 1))
	sleep 10
done
logger -t edition "antivirus: the virus list could not be downloaded in two hours"
exit 1
