#!/bin/sh
#
# Copyright (C) {{COPYRIGHT_YEAR}} {{COMPANY_NAME}}
# All rights reserved. BSD 2-Clause licence, see /usr/local/share/edition/LICENSE.
#
# Started by login(1) through /etc/pam.d/login, before the console menu opens. While root still
# has the initial or the factory password, it asks for an own one. It always ends with 0.

[ "$PAM_USER" = root ] || exit 0
PATH=/sbin:/bin:/usr/sbin:/usr/bin:/usr/local/sbin:/usr/local/bin
HOOK=/usr/local/etc/rc.syshook.d/early/05-edition
$HOOK first || exit 0
(exec < /dev/tty) 2>/dev/null || exit 0
exec < /dev/tty > /dev/tty 2>&1

trap '' INT QUIT TSTP
trap 'stty echo' EXIT
stty -echo		# for the whole time, so fast typing is never shown
ask() {
	printf '%s' "$1"
	IFS= read -r answer
	code=$?
	echo
	return $code
}

echo
echo "=========================================================================="
echo "  Welcome to {{PRODUCT_NAME}}. Please choose your own password for root."
echo "  You use it here and on the web pages. At least 10 characters."
echo "=========================================================================="
while :; do
	echo
	ask "  New password: " || exit 0
	new=$answer
	if [ ${#new} -lt 10 ] || [ ${#new} -gt 72 ]; then
		echo "  Use 10 to 72 characters."
		continue
	fi
	if [ "$new" = "$(cat /conf/edition-initial-password 2>/dev/null)" ]; then
		echo "  Choose a new password, not the first one."
		continue
	fi
	ask "  Repeat it:    " || exit 0
	if [ "$new" != "$answer" ]; then
		echo "  The passwords do not match. Try again."
		continue
	fi
	echo "  Saving ..."
	printf '%s\n' "$new" | /usr/local/opnsense/scripts/shell/password.php root -h 0 >/dev/null 2>&1
	if $HOOK first; then
		echo "  The password could not be saved. Try again."
		continue
	fi
	break
done
$HOOK check
echo "  Your password is saved."
exit 0
