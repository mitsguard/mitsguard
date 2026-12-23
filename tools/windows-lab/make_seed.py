"""Create a NoCloud cloud-init seed ISO (volume 'cidata') that enables root SSH with a key.

Usage: python make_seed.py <public-key-file> <out.iso> <hostname>
Needs: pip install pycdlib
"""
import io
import sys

import pycdlib

pub_key_path, out_iso, hostname = sys.argv[1], sys.argv[2], sys.argv[3]
pub = open(pub_key_path, encoding="utf-8").read().strip()

user_data = f"""#!/bin/sh
mkdir -p /root/.ssh
echo '{pub}' > /root/.ssh/authorized_keys
chmod 700 /root/.ssh
chmod 600 /root/.ssh/authorized_keys
sysrc sshd_enable=YES
grep -q '^PermitRootLogin' /etc/ssh/sshd_config || echo 'PermitRootLogin prohibit-password' >> /etc/ssh/sshd_config
service sshd restart || service sshd start
"""
meta_data = f"instance-id: {hostname}\nlocal-hostname: {hostname}\n"

iso = pycdlib.PyCdlib()
iso.new(interchange_level=3, joliet=3, rock_ridge="1.09", vol_ident="cidata")
for name, text in (("user-data", user_data), ("meta-data", meta_data)):
    data = text.encode()
    iso.add_fp(io.BytesIO(data), len(data), "/" + name.upper().replace("-", "_") + ".;1",
               rr_name=name, joliet_path="/" + name)
iso.write(out_iso)
iso.close()
print("seed written:", out_iso)
