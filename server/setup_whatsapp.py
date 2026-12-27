"""Run inside ubuntu-matjari as the Odoo service user, never in Flutter."""
import getpass
import json
import os
import re
import sys
import tempfile

if not sys.stdin.isatty():
    sys.exit("Interactive terminal required")
path = '/opt/matjari-whatsapp.json'
if os.path.exists(path) and input('Replace previous configuration? [y/N] ').lower() != 'y':
    sys.exit('Unchanged')
sender = input('Phone Number ID: ').strip()
messaging_account = input('Messaging Account ID / WABA ID (optional): ').strip()
version = input('Graph API version shown by Meta (vNN.0): ').strip()
template = input('Approved authentication template [matjari_login]: ').strip() or 'matjari_login'
lang = input('Language code [ar]: ').strip() or 'ar'
if not (re.fullmatch('[0-9]{5,25}', sender) and re.fullmatch(r'v[0-9]{2}\.0', version)
        and (not messaging_account or re.fullmatch('[0-9]{5,25}', messaging_account))
        and re.fullmatch('[a-z0-9_]{1,512}', template) and re.fullmatch('[a-z]{2,3}(_[A-Z]{2})?', lang)):
    sys.exit('Invalid configuration')
token = getpass.getpass('Access token (hidden): ').strip()
if not token or any(c.isspace() for c in token):
    sys.exit('Invalid token')
with tempfile.NamedTemporaryFile('w', dir='/opt', delete=False) as handle:
    os.fchmod(handle.fileno(), 0o600)
    json.dump(dict(MATJARI_WA_TOKEN=token, MATJARI_WA_PHONE_ID=sender, MATJARI_WA_VERSION=version,
                   MATJARI_WA_TEMPLATE=template, MATJARI_WA_LANG=lang,
                   MATJARI_WA_MESSAGING_ACCOUNT_ID=messaging_account), handle)
os.replace(handle.name, path)
print('Saved locally. No message sent.')
