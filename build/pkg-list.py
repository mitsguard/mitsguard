# Prints every installed package of an OPNsense root file system as TSV:
#   name  version  origin  flavor  licences
# An empty field is written as "-": shells collapse consecutive tabs when reading.
# Licences are joined with " OR " / " AND " as the package declares them.
#
# Runs with the image's own Python, from stdin, so it also works on a
# read-only file system (ISO):
#   chroot <root> /usr/local/bin/python3 - < build/pkg-list.py
# Reads the pkg database directly (immutable mode: nothing is written).

import sqlite3
import sys

DB = "file:/var/db/pkg/local.sqlite?mode=ro&immutable=1"
LOGIC = {124: " OR ", 38: " AND "}   # pkg's LICENSE_OR ('|') and LICENSE_AND ('&')

con = sqlite3.connect(DB, uri=True)
cur = con.cursor()

flavors = dict(cur.execute(
    "SELECT pa.package_id, v.annotation FROM pkg_annotation pa"
    " JOIN annotation t ON t.annotation_id = pa.tag_id"
    " JOIN annotation v ON v.annotation_id = pa.value_id"
    " WHERE t.annotation = 'flavor'"))

licences = {}
for pid, lic in cur.execute(
        "SELECT pl.package_id, l.name FROM pkg_licenses pl"
        " JOIN licenses l ON l.id = pl.license_id ORDER BY l.name"):
    licences.setdefault(pid, []).append(lic)

out = sys.stdout
out.write("name\tversion\torigin\tflavor\tlicences\n")
for pid, name, version, origin, logic in cur.execute(
        "SELECT id, name, version, origin, licenselogic FROM packages ORDER BY name"):
    lic = LOGIC.get(logic, " AND ").join(licences.get(pid, [])) or "UNKNOWN"
    out.write("\t".join([name, version, origin, flavors.get(pid) or "-", lic]) + "\n")
