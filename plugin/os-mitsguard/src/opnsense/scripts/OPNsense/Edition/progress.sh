#!/bin/sh
# Prints the progress of the last security profile run (JSON) for the overview page.
if [ -f /tmp/edition-progress.json ]; then
	cat /tmp/edition-progress.json
else
	echo '{"state":"idle","steps":[]}'
fi
