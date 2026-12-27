"""Meta Cloud API phone sign-in for Odoo 20. No credentials in Flutter."""
import hashlib
import hmac
import os
import json
import stat
import re
import secrets
from datetime import timedelta

import requests
from odoo import fields, http, models
from odoo.exceptions import AccessDenied
from odoo.http import request
from odoo.http.session import authenticate, save_session
from odoo.addons.matjari_phone_identity.phone import canonical_phone


_PROOF = object()


class Users(models.Model):
    _inherit = 'res.users'

    def _check_credentials(self, credential, env):
        if credential.get('type') != 'matjari_whatsapp':
            return super()._check_credentials(credential, env)
        if (credential.get('proof') is not _PROOF or self.id != credential.get('uid')
                or not self.active or self._is_public()):
            raise AccessDenied()
        return dict(uid=self.id, auth_method='matjari_whatsapp', mfa='default')


def settings():
    path = '/opt/matjari-whatsapp.json'
    if not os.path.exists(path):
        return os.environ
    with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW), 'r') as handle:
        info = os.fstat(handle.fileno())
        if info.st_uid != os.geteuid() or info.st_mode & 0o077 or not stat.S_ISREG(info.st_mode):
            return {}
        return json.load(handle)


def send(number, code):
    try:
        config = settings()
    except (OSError, ValueError):
        return 'configuration'
    if not hasattr(config, 'get'):
        return 'configuration'
    token = config.get('MATJARI_WA_TOKEN', '')
    sender = config.get('MATJARI_WA_PHONE_ID', '')
    version = config.get('MATJARI_WA_VERSION', '')
    messaging_account = config.get('MATJARI_WA_MESSAGING_ACCOUNT_ID', '')
    template = config.get('MATJARI_WA_TEMPLATE', 'matjari_login')
    lang = config.get('MATJARI_WA_LANG', 'ar')
    if not (token and re.fullmatch(r'[0-9]{5,25}', sender)
            and re.fullmatch(r'v[0-9]{2}\.0', version)):
        return 'configuration'
    if not isinstance(messaging_account, str) or (messaging_account and
            not re.fullmatch(r'[0-9]{5,25}', messaging_account)):
        return 'configuration'
    params = [dict(type='text', text=code)]
    payload = dict(messaging_product='whatsapp', to=number[1:], type='template',
                   template=dict(name=template, language=dict(code=lang), components=[
                       dict(type='body', parameters=params),
                       dict(type='button', sub_type='url', index='0', parameters=params)]))
    if messaging_account:
        payload['messaging_account_id'] = messaging_account
    try:
        response = requests.post(f'https://graph.facebook.com/{version}/{sender}/messages',
            json=payload, headers={'Authorization': 'Bearer ' + token},
            timeout=(3, 8), allow_redirects=False)
        if response.status_code == 200 and response.json()['messages'][0]['id']:
            return 'sent'
    except (requests.RequestException, ValueError, KeyError, IndexError, TypeError):
        pass
    return 'delivery'


def digest(key, code):
    return hmac.new(key.encode(), code.encode(), hashlib.sha256).hexdigest()


def matches(flow, key, code, now):
    return (flow.stage == 'new' and flow.expires > now and flow.attempts < 5
            and isinstance(code, str) and bool(re.fullmatch('[0-9]{6}', code))
            and hmac.compare_digest(flow.sid.split(':')[-1], digest(key, code)))


def valid_request(db, purpose):
    return (db == request.db and request.httprequest.headers.get('X-Matjari') == 'mobile'
            and purpose in ('login', 'signup', 'password', 'link')
            and bool(request.session.uid) == (purpose in ('password', 'link')))


class WhatsApp(http.Controller):
    @http.route('/matjari_router/v1/wa/start', type='jsonrpc', auth='public', methods=['POST'])
    def start(self, db, purpose, phone=''):
        if not valid_request(db, purpose):
            raise AccessDenied()
        env = request.env
        identities = env['matjari.phone.identity'].sudo()
        if purpose == 'password':
            identity = identities.search([('user_id', '=', env.uid)], limit=1)
            if not identity:
                return 'unverified'
            phone = identity.number
        try:
            number = canonical_phone(phone)
        except (ValueError, TypeError, AttributeError):
            return 'invalid'
        ip = hashlib.sha256((request.httprequest.remote_addr or '').encode()).hexdigest()
        flows = env['matjari.phone.challenge'].sudo().with_context({})
        now = fields.Datetime.now()
        prefix = 'meta:' + ip + ':'
        for item in (ip, number):
            env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))', ['matjari-wa:' + item])
        if (flows.search_count([('number', '=', number), ('create_date', '>', now - timedelta(minutes=1))])
                or flows.search_count([('sid', '=like', prefix + '%'),
                    ('create_date', '>', now - timedelta(minutes=5))]) >= 12):
            return 'wait'
        linked = identities.search([('number', '=', number)], limit=1)
        uid = request.session.uid or (linked.user_id.id if linked else False)
        code = f'{secrets.randbelow(1000000):06d}'
        key = secrets.token_hex(32)
        old = flows.search([('number', '=', number), ('sid', '=like', 'meta:%'),
                            ('stage', '=', 'new')])
        if old:
            old.write({'stage':'done'})
        flow = flows.create(dict(number=number, user_id=uid, channel='whatsapp',
            sid=prefix + digest(key, code), stage='new', expires=now + timedelta(minutes=5)))
        result = send(number, code)
        if result != 'sent':
            flow.stage = 'done'
            return result
        request.session['matjari_wa'] = [flow.id, key, purpose, request.session.uid or False]
        return 'sent'

    @http.route('/matjari_router/v1/wa/check', type='jsonrpc', auth='public', methods=['POST'])
    def check(self, db, purpose, code, name='', password='', current=''):
        saved = request.session.get('matjari_wa')
        if (not valid_request(db, purpose) or not saved or saved[2] != purpose
                or saved[3] != (request.session.uid or False)):
            return 'expired'
        env = request.env
        env.cr.execute('SELECT id FROM matjari_phone_challenge WHERE id=%s FOR UPDATE', [saved[0]])
        if not env.cr.fetchone():
            return 'expired'
        flow = env['matjari.phone.challenge'].sudo().browse(saved[0])
        flow.invalidate_recordset()
        if not matches(flow, saved[1], code, fields.Datetime.now()):
            if flow.stage == 'new':
                flow.attempts += 1
                if flow.attempts >= 5:
                    flow.stage = 'done'
            return 'invalid'
        flow.stage = 'done'
        request.session.pop('matjari_wa', None)
        number = flow.number
        identities = env['matjari.phone.identity'].sudo()
        linked = identities.search([('number', '=', number)], limit=1)
        users = env['res.users'].sudo().with_context(active_test=False)
        existing = users.search([('login', '=', number)], limit=1)
        if purpose in ('link', 'password') and (not isinstance(current, str) or len(current) > 256):
            return 'invalid'
        if purpose == 'link':
            if linked or (existing and existing.id != env.uid) or identities.search_count([('user_id','=',env.uid)]):
                return 'conflict'
            try:
                env.user._check_credentials(dict(type='password', login=env.user.login,
                                                 password=current), {'interactive': True})
            except AccessDenied:
                return 'current'
            identities._bind(env.user.sudo(), number, 'whatsapp')
            return 'linked'
        if purpose == 'signup':
            if existing or linked:
                return 'conflict'
            if not isinstance(name, str) or not 1 <= len(name.strip()) <= 150:
                return 'invalid'
            user = users.with_context(active_test=True)._create_user_from_template(
                dict(name=name.strip(), login=number))
            if not user.share or user._is_public():
                raise AccessDenied()
            identities._bind(user, number, 'whatsapp')
        else:
            user = linked.user_id if linked else None
            if not user or user != existing or user.id != flow.user_id.id or not user.active:
                return 'unverified'
        if purpose == 'password':
            if user.id != env.uid or not isinstance(password, str) or not 10 <= len(password.strip()) <= 256:
                return 'invalid'
            env.cr.execute('SELECT COALESCE(password, %s) != %s FROM res_users WHERE id=%s FOR UPDATE',
                           ['', '', env.uid])
            if env.cr.fetchone()[0]:
                try:
                    env.user.change_password(current, password)
                except AccessDenied:
                    return 'current'
            else:
                env.user._change_password(password)
            return 'saved'
        info = authenticate(request.session, env, dict(type='matjari_whatsapp',
            login=number, uid=user.id, proof=_PROOF))
        if request.session.uid != info['uid']:
            return 'mfa'
        request.session.db = db
        save_session(request, request.env)
        return request.env['ir.http'].with_user(info['uid']).session_info()
