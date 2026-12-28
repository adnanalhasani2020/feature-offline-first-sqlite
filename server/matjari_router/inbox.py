"""Scoped, read-only directory and summary; only receipt cursors are written."""
from odoo import http, fields, models
from odoo.http import request
from odoo.exceptions import AccessError, ValidationError, UserError
from odoo.tools import html2plaintext

from .operations import Operations, company_env, reader
from .mobile_sale import invoice_partner


class InboxReceipt(models.Model):
    _name = 'matjari.inbox.receipt'
    _description = 'Private conversation read cursor'
    user_id = fields.Many2one('res.users', required=True, ondelete='cascade')
    kind = fields.Char(required=True)
    resource_id = fields.Integer(required=True)
    company_key = fields.Integer(required=True, default=0)
    last_id = fields.Integer(required=True)
    _unique = models.Constraint('UNIQUE(user_id, kind, resource_id, company_key)', 'Unique read cursor')


def ident(value):
    if type(value) is not int or not 0 < value <= 2147483647:
        raise ValidationError('Invalid ID')
    return value


def relationship(env, kind, resource, company=None):
    ident(resource)
    if kind in ('merchant', 'customer'):
        if kind == 'merchant' and company is not None:
            raise AccessError('Invalid relationship scope')
        if kind == 'customer':
            ident(company)
        model = env['matjari.merchant.account'].with_context({})
        record = model._chat_account(resource, company)
        return model, record
    if kind == 'family' and company is None:
        model = env['matjari.family.member'].with_context({})
        return model, model._chat_scope(resource)
    raise AccessError('Invalid relationship scope')


def preview(env, model, record, kind, company):
    domain = model._chat_domain(record)
    messages = env['mail.message'].sudo().with_context({})
    latest = messages.search(domain, order='id desc', limit=1)
    receipt = env['matjari.inbox.receipt'].sudo().search([
        ('user_id', '=', env.uid), ('kind', '=', kind), ('resource_id', '=', record.id),
        ('company_key', '=', company or 0)], limit=1)
    unread = messages.search_count(domain + [('id', '>', (receipt.last_id if receipt else 0)),
        ('author_id', '!=', env.user.partner_id.id)])
    return dict(last_id=latest.id or None,
                last_text=html2plaintext(str(latest.body or ''))[:240] if latest else '',
                last_date=fields.Datetime.to_string(latest.date) if latest else None, unread=unread)


def safe_phone(env, partner):
    # Do not expose verified login identities or sudo a private contact.
    try:
        contact = env['res.partner'].search([('id', '=', partner.id)], limit=1)
        return contact.phone or None if contact else None
    except AccessError:
        return None


def native_peer(env, channel):
    if channel.channel_type != 'chat':
        return None
    others = channel.channel_member_ids.filtered(lambda m: m.partner_id and m.partner_id != env.user.partner_id)
    return others.partner_id if len(others) == 1 else None


def presence(env, peer):
    if not peer:
        return None
    try:
        p = env['res.partner'].search([('id', '=', peer.id)], limit=1)
        if not p or 'main_user_id' not in p._fields:
            return None
        user = p.main_user_id
        if user and 'im_status' in user._fields and user.has_access('read'):
            status = user.im_status
            return status if status in ('online', 'away', 'offline') else None
    except AccessError:
        pass
    return None


def native_channel(env, resource):
    ident(resource)
    member = env['discuss.channel.member'].search([
        ('partner_id', '=', env.user.partner_id.id), ('channel_id', '=', resource),
        ('channel_id.active', '=', True)], limit=1)
    if not member:
        raise AccessError('Conversation unavailable')
    return member.channel_id


def native_preview(env, channel):
    latest = env['mail.message'].search([
        ('model', '=', 'discuss.channel'), ('res_id', '=', channel.id),
        ('message_type', '!=', 'user_notification')], order='id desc', limit=1)
    return dict(last_text=html2plaintext(str(latest.body or ''))[:240] if latest else '',
                last_date=fields.Datetime.to_string(latest.date) if latest else None,
                presence=presence(env, native_peer(env, channel)))



def needs_attention(env, model, record, kind, company, attention):
    if kind not in ('customer', 'merchant'):
        return False
    try:
        if attention == 'due' and hasattr(model, '_legacy_account'):
            scoped = model._legacy_account(record.id, company)
            balance = scoped._overview_balance(fields.Date.today())
            return bool(balance.get('available') and balance.get('net_receivable', 0) > 0)
        if attention == 'pending' and hasattr(model, '_remote_account'):
            scoped = model._remote_account(record.id, company, active=False)
            orders = env['sale.order']
            if company is None:
                orders = orders.sudo()
            orders = orders.with_context({}, allowed_company_ids=[scoped.company_id.id]).with_company(scoped.company_id)
            return bool(orders.search_count([
                ('matjari_remote_account_id', '=', scoped.id), ('company_id', '=', scoped.company_id.id),
                ('partner_id', '=', scoped.partner_id.id), ('partner_invoice_id', '=', scoped.partner_id.id),
                ('partner_shipping_id', '=', scoped.partner_id.id), ('state', 'in', ('draft', 'sent')),
                ('matjari_remote_stage', 'in', ('requested', 'offered', 'accepted'))]))
    except (AccessError, ValidationError):
        return False
    return False

class Inbox(http.Controller):
    @http.route('/matjari_router/v1/inbox/list', type='jsonrpc', auth='user', methods=['POST'])
    def directory(self, kind, company=None, before=None, attention=None, query=""):
        env = request.env
        if before is not None:
            ident(before)
        if not isinstance(query, str) or len(query) > 100:
            raise ValidationError('Invalid search')
        query = query.strip()
        if attention not in (None, 'due', 'pending'):
            raise ValidationError('Invalid attention filter')
        if kind == 'supplier':
            if attention is not None:
                return dict(rows=[], next=None)
            ident(company)
            page = Operations().suppliers(company, query=query, before_id=before)
            return dict(rows=[dict(id=row['id'], name=row['name'], company=company,
                kind=kind, last_text='', unread=None) for row in page['rows']],
                next=page['next_before_id'])
        if kind == 'family':
            if company is not None:
                raise AccessError('Invalid scope')
            model = env['matjari.family.member'].with_context({})
            page = model._chat_directory(before)
        elif kind in ('merchant', 'customer'):
            if kind == 'customer':
                ident(company)
            elif company is not None:
                raise AccessError('Invalid scope')
            model = env['matjari.merchant.account'].with_context({})
            page = model._list(company_id=company, before_id=before, state='active', query=query)
        else:
            raise ValidationError('Invalid directory')
        rows = []
        for row in page['rows']:
            try:
                checked, record = relationship(env, kind, row['id'], company)
                # The family add-on already scopes the page to active owner/member
                # conversations. Match the permitted names only, before message reads.
                if kind == 'family' and query and query.casefold() not in (
                        str(row.get('name', '')) + ' ' + str(row.get('family', ''))).casefold():
                    continue
                if attention and not needs_attention(env, checked, record, kind, company, attention):
                    continue
                name = row['name'] if kind == 'family' else row['customer' if kind == 'customer' else 'merchant']
                peer = (record.family_id.owner_id if env.uid == record.user_id.id else record.user_id).partner_id if kind == 'family' else (record.partner_id if kind == 'customer' else None)
                rows.append(dict(id=record.id, name=name, kind=kind, company=company,
                    detail=row.get('family') if kind == 'family' else record.company_id.name,
                    family_id=row.get('family_id'), merchant_company=record.company_id.id if kind != 'family' else None, presence=presence(env, peer),
                    **preview(env, checked, record, kind, company)))
            except AccessError:
                continue
        return dict(rows=rows, next=page['next_before_id'])

    @http.route('/matjari_router/v1/inbox/native', type='jsonrpc', auth='user', methods=['POST'])
    def native(self, ids):
        if not isinstance(ids, list) or len(ids) > 50:
            raise ValidationError('Invalid channels')
        result = {}
        for resource in set(ident(value) for value in ids):
            try:
                channel = native_channel(request.env, resource)
                result[str(resource)] = native_preview(request.env, channel)
            except AccessError:
                continue
        return result

    @http.route('/matjari_router/v1/inbox/read', type='jsonrpc', auth='user', methods=['POST'])
    def read_receipt(self, kind, resource, last_id, company=None):
        env = request.env
        ident(last_id)
        model, record = relationship(env, kind, resource, company)
        if not env['mail.message'].sudo().with_context({}).search_count(
                model._chat_domain(record) + [('id', '=', last_id)]):
            raise AccessError('Message unavailable')
        # Only the current user's cursor, monotonic across devices.
        env.cr.execute('''INSERT INTO matjari_inbox_receipt
            (user_id, kind, resource_id, company_key, last_id)
            VALUES (%s, %s, %s, %s, %s)
            ON CONFLICT (user_id, kind, resource_id, company_key)
            DO UPDATE SET last_id = GREATEST(matjari_inbox_receipt.last_id, EXCLUDED.last_id)''',
            (env.uid, kind, resource, company or 0, last_id))
        return True

    @http.route('/matjari_router/v1/inbox/actions', type='jsonrpc', auth='user', methods=['POST'])
    def actions(self, kind, resource, company=None):
        """Discover only read/review actions for the authenticated relationship."""
        env = request.env
        ident(resource)
        actions = []
        result = dict(kind=kind, resource=resource, company=company, actions=actions)
        if kind == 'native':
            if company is not None:
                raise AccessError('Invalid scope')
            native_channel(env, resource)
            return result
        if kind == 'supplier':
            scoped = company_env(ident(company))
            supplier = reader(scoped, 'res.partner').search([
                ('id', '=', resource), ('supplier_rank', '>', 0),
                ('company_id', 'in', (False, company))], limit=1)
            if not supplier:
                raise AccessError('Supplier unavailable')
            caps = Operations().capabilities(company)
            if caps['purchase']:
                actions.append('purchase')
            if caps['bills']:
                actions.append('bills')
            return result
        model, account = relationship(env, kind, resource, company)
        def installed(name):
            return bool(env['ir.module.module'].sudo().search_count([
                ('name', '=', name), ('state', '=', 'installed')]))
        if kind == 'family':
            if installed('matjari_family_commerce'):
                actions.append('family_grants')
                result['family_id'] = account.family_id.id
                result['family_owner'] = account.family_id.owner_id.id == env.uid
            return result
        if hasattr(model, '_remote_account'):
            try:
                model._remote_account(resource, company, active=False)
                actions.append('orders')
                if kind == 'merchant':
                    model._remote_account(resource, company)
                    actions.append('shopping')
            except (AccessError, UserError):
                pass
        if hasattr(model, '_legacy_account'):
            try:
                finance = model._legacy_account(resource, company)
                finance._statement_partners()
                if hasattr(model, '_statement'):
                    actions.append('statement')
                if hasattr(model, '_invoices') and hasattr(model, '_invoice_detail'):
                    actions.append('invoices')
                if hasattr(model, '_payments'):
                    actions.append('payments')
                if hasattr(model, '_credit_get'):
                    model._credit_get(resource, company)
                    actions.append('credit')
            except (AccessError, UserError):
                pass
        if kind == 'customer':
            try:
                scoped = company_env(company)
                if scoped['account.move'].has_access('create'):
                    # Resolve the accounting contact from the authorized relationship,
                    # never from a client-supplied customer record ID.
                    partner = invoice_partner(scoped, account.partner_id.id)
                    result['invoice_partner'] = partner.id
                    actions.append('new_invoice')
            except (AccessError, UserError):
                pass
        # Voucher list is itself checked by the client against its existing native
        # endpoint before showing the action, including the exact relationship.
        if installed('matjari_vouchers'):
            actions.append('voucher_candidate')
        return result

    @http.route('/matjari_router/v1/inbox/profile', type='jsonrpc', auth='user', methods=['POST'])
    def profile(self, kind, resource, company=None):
        env = request.env
        ident(resource)
        if kind == 'native':
            channel = native_channel(env, resource)
            peer = native_peer(env, channel)
            return dict(name=peer.name if peer else channel.name, phone=safe_phone(env, peer) if peer else None,
                        presence=presence(env, peer), **{k:v for k,v in native_preview(env, channel).items() if k != 'presence'})
        if kind == 'supplier':
            scoped = company_env(ident(company))
            partner = reader(scoped, 'res.partner').search([('id', '=', resource),
                ('supplier_rank', '>', 0), ('company_id', 'in', (False, company))], limit=1)
            if not partner:
                raise AccessError('Supplier unavailable')
            return dict(name=partner.display_name, phone=partner.phone or None, city=partner.city or None)
        model, record = relationship(env, kind, resource, company)
        if kind == 'family':
            family = record.family_id
            peer = family.owner_id if record.user_id.id == env.uid else record.user_id
            result = dict(name=peer.name, phone=safe_phone(env, peer.partner_id),
                role='owner' if peer.id == family.owner_id.id else 'member', family=family.name,
                presence=presence(env, peer.partner_id), joined=str(record.create_date.date()))
            # Member counts are owner-only; never expose other private families.
            if family.owner_id.id == env.uid:
                result['members'] = len(family.member_ids.filtered(lambda m: m.state == 'active'))
            return result
        peer = record.partner_id if kind == 'customer' else record.company_id.partner_id
        result = dict(name=record.user_id.name if kind == 'customer' else record.company_id.name,
            phone=safe_phone(env, peer), joined=str(record.create_date.date()), state=record.state,
            currency=record.company_id.currency_id.name, presence=presence(env, peer) if kind == 'customer' else None)
        # Re-use the finance manager gate, including native accounting group.
        if hasattr(model, '_legacy_account') and hasattr(record, '_overview_balance'):
            try:
                finance = model._legacy_account(resource, company)
                balance = finance._overview_balance(fields.Date.today())
                if balance.get('available'):
                    result.update({k: balance[k] for k in ('gross_receivable', 'unapplied_credit', 'net_receivable')})
                if hasattr(model, '_credit_get'):
                    credit = model._credit_get(resource, company)
                    if credit.get('configured'):
                        result['credit_limit'] = credit['credit_limit']
                if hasattr(model, '_payments'):
                    payments = model._payments(resource, company)
                    if payments.get('rows'):
                        payment = payments['rows'][0]
                        result['last_payment'] = {k: payment[k] for k in ('date', 'amount', 'currency') if k in payment}
            except (AccessError, ValidationError):
                pass
        if hasattr(model, '_remote_list'):
            try:
                orders = model._remote_list(resource, company)['rows']
                if orders:
                    result['last_order'] = {k: orders[0][k] for k in ('number', 'total', 'currency', 'stage', 'state') if k in orders[0]}
            except (AccessError, ValidationError):
                pass
        return result
