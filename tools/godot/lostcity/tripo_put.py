"""Uploads one picture with a Tripo upload grant. usage: tripo_put.py FILE < grant.json   (the reply of tripo_create_image_upload_grant)
Never print or save the grant: its address is a key."""
import json, subprocess, sys
g = json.load(sys.stdin); g = g.get("upload_grant", g)
h = [x for k, v in g["required_headers"].items() for x in ("-H", f"{k}: {v}")]
r = subprocess.run(["curl", "-sS", "-w", " %{http_code}", "-X", "PUT", *h, "--data-binary", "@" + sys.argv[1], g["upload_url"]], capture_output=True, text=True)
print(sys.argv[1], r.stdout[-160:], r.stderr[-160:]); sys.exit(0 if r.stdout.endswith(" 200") else 1)
