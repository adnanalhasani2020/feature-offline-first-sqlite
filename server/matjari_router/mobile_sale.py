import math
from odoo import http, Command, fields
from odoo.http import request
from odoo.exceptions import UserError, AccessError


def scope(company=None):
    env = request.env
    if not env.user.has_group('base.group_user'):
        raise AccessError('هذه الشاشة للتاجر فقط')
    if company is None:
        company = env.company.id
    if type(company) is not int or company not in env.user.company_ids.ids:
        raise AccessError('لا تملك صلاحية العمل في هذا المتجر')
    return env(context=dict(env.context, allowed_company_ids=[company]))


def products(env):
    return env['product.product'].with_company(env.company).with_context(allowed_company_ids=[env.company.id])


class MobileSale(http.Controller):
    @http.route('/matjari_router/v1/workspaces', type='jsonrpc', auth='user', methods=['POST'])
    def workspaces(self):
        env = request.env
        user = env.user
        rows = []
        if user.has_group('base.group_user'):
            manager = user.has_group('base.group_system')
            for company in user.company_ids:
                scoped = scope(company.id)
                rows.append(dict(id=company.id, name=company.name, manager=manager,
                                 invoice=scoped['account.move'].has_access('create')))
        return dict(uid=env.uid, companies=rows)

    @http.route('/matjari_router/v1/sale/list', type='jsonrpc', auth='user', methods=['POST'])
    def catalog(self, customers=False, query='', after=0, company=None):
        env = scope(company)
        if not isinstance(query, str) or len(query)>150 or type(after) is not int or after<0:
            raise UserError('بحث غير صالح')
        model = env['res.partner'] if customers else products(env)
        domain = [('company_id','in',[False,env.company.id]),('id','>',after)]
        if not customers:
            domain += [('sale_ok','=',True)]
        if query:
            domain += [('display_name','ilike',query)] if customers else ['|',('display_name','ilike',query),('barcode','=',query)]
        rows = model.search(domain, order='id', limit=61)
        counts={}
        if not customers and rows and env['account.move.line'].has_access('read'):
            today=fields.Date.context_today(env.user)
            history=env['account.move.line'].search([
                ('company_id','=',env.company.id),('product_id','in',rows.ids),
                ('parent_state','=','posted'),('move_id.move_type','=','out_invoice'),
                ('display_type','=','product')],order='date desc,id desc',limit=3000)
            for line in history:
                stats=counts.setdefault(line.product_id.id,[0,0,0])
                stats[0]+=1
                stats[1]+=int(line.date==today)
                stats[2]+=int(line.date.month==today.month)
        def item(p):
            data = dict(id=p.id,name=p.display_name)
            if not customers:
                units = [p.uom_id]
                if 'uom_ids' in p._fields:
                    units += [u for u in p.uom_ids if u != p.uom_id]
                image=p.with_context(bin_size=False).image_128
                data.update(stats=counts.get(p.id,[0,0,0]),image=image.decode() if isinstance(image,bytes) else image,
                            category=p.categ_id.display_name,barcode=p.barcode or '',
                            stock=p.free_qty if 'free_qty' in p._fields and p.is_storable else None,
                            units=[dict(id=u.id,name=u.name,price=p.uom_id._compute_price(p.lst_price,u),
                                        factor=u._compute_quantity(1,p.uom_id,round=False)) for u in units])
            return data
        return dict(company=env.company.id,currency=env.company.currency_id.name,
                    rows=[item(p) for p in rows[:60]],more=len(rows)>60)

    @http.route('/matjari_router/v1/sale/draft', type='jsonrpc', auth='user', methods=['POST'])
    def draft(self, company, customer, lines, discount, method, paid, note, token):
        import re
        env=scope(company)
        def amount(x):
            return type(x) in (float,int) and 0<=x<=1e10 and math.isfinite(x)
        if (company!=env.company.id or type(customer) is not int or not isinstance(lines,list)
                or not 1<=len(lines)<=100 or not amount(discount) or not amount(paid)
                or method not in ('cash','credit','partial') or not isinstance(note,str) or len(note)>500
                or not isinstance(token,str) or not re.fullmatch('[0-9a-f]{32}',token)):
            raise UserError('تحقق من بيانات الفاتورة')
        ref=f'MOB-{company}-{env.uid}-{token}'
        env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))',[ref])
        moves=env['account.move'].with_company(env.company)
        old=moves.search([('ref','=',ref),('company_id','=',company),('move_type','=','out_invoice')],limit=1)
        if old:
            return dict(id=old.id,total=old.amount_total)
        partner=env['res.partner'].search([('id','=',customer),('company_id','in',[False,company])],limit=1)
        if not partner:
            raise UserError('اختر العميل')
        values=[]
        subtotal=0
        counts={}
        for row in lines:
            qty=row['qty']
            if not amount(qty) or not qty or type(row['gift']) is not bool or type(row['id']) is not int:
                raise UserError('كمية غير صالحة')
            p=products(env).search([('id','=',row['id']),('sale_ok','=',True),('company_id','in',[False,company])],limit=1)
            if not p:
                raise UserError('الصنف غير متاح')
            u=p.uom_id
            if row['unit']!=u.id:
                u=p.uom_ids.filtered(lambda x:x.id==row['unit']) if 'uom_ids' in p._fields else False
                if not u:
                    raise UserError('وحدة غير متاحة')
            counts[p.id]=counts.get(p.id,0)+u._compute_quantity(qty,p.uom_id,round=False)
            if 'free_qty' in p._fields and p.is_storable and counts[p.id]>p.free_qty:
                raise UserError('الكمية غير متاحة')
            price=p.uom_id._compute_price(p.lst_price,u)
            if price!=row['price'] or price<0:
                raise UserError('تغير السعر، أعد تحميل الأصناف')
            if not row['gift']:
                subtotal+=qty*price
            values.append(dict(product_id=p.id,product_uom_id=u.id,quantity=qty,price_unit=price,
                               discount=100 if row['gift'] else 0))
        if discount>subtotal or (method=='partial' and not 0<paid<subtotal-discount):
            raise UserError('راجع الخصم والمقدم')
        for v in values:
            if not v['discount'] and subtotal:
                v['discount']=100*discount/subtotal
        move=moves.create(dict(move_type='out_invoice',company_id=company,partner_id=customer,ref=ref,
            currency_id=env.company.currency_id.id,invoice_line_ids=[Command.create(v) for v in values]))
        from markupsafe import escape
        move.narration=escape(f'{note} | طريقة الدفع المقترحة: {method} | مقدم مقترح: {paid} | لم يسجل قبض')
        return dict(id=move.id,total=move.amount_total)

    @staticmethod
    def _sale_history_row(move):
        return dict(id=move.id, number=move.name or '/', customer=move.partner_id.display_name,
                    date=str(move.invoice_date or move.date), state=move.state,
                    payment_state=move.payment_state or 'not_paid',
                    currency=move.currency_id.name, total=move.amount_total,
                    remaining=move.amount_residual,
                    editable=bool(move.state=='draft' and move.ref and move.ref.startswith(f'MOB-{move.company_id.id}-') and move.currency_id==move.company_id.currency_id and move.has_access('write')))

    @http.route('/matjari_router/v1/sale/history', type='jsonrpc', auth='user', methods=['POST'])
    def sale_history(self, company, query='', state='all', before_id=None):
        env = scope(company)
        if (type(company) is not int or company != env.company.id
                or not isinstance(query, str) or len(query) > 100
                or state not in ('all', 'draft', 'posted', 'cancel')
                or (before_id is not None and (type(before_id) is not int or before_id <= 0))):
            raise UserError('معايير البحث غير صالحة')
        # Native ACLs, record rules and explicit company scope; no sudo.
        domain = [('company_id', '=', company), ('move_type', '=', 'out_invoice')]
        if state != 'all':
            domain.append(('state', '=', state))
        if before_id is not None:
            domain.append(('id', '<', before_id))
        query = query.strip()
        if query:
            domain += ['|', ('name', 'ilike', query), ('partner_id.name', 'ilike', query)]
        moves = env['account.move'].search(domain, order='id desc', limit=26)
        page = moves[:25]
        return dict(company_id=company, rows=[self._sale_history_row(m) for m in page],
                    next_before_id=page[-1].id if len(moves) > 25 else None)

    @http.route('/matjari_router/v1/sale/detail', type='jsonrpc', auth='user', methods=['POST'])
    def sale_detail(self, company, invoice_id, after_id=0):
        env = scope(company)
        if (type(company) is not int or company != env.company.id
                or type(invoice_id) is not int or invoice_id <= 0
                or type(after_id) is not int or after_id < 0):
            raise UserError('فاتورة غير صالحة')
        move = env['account.move'].search([
            ('id', '=', invoice_id), ('company_id', '=', company),
            ('move_type', '=', 'out_invoice')], limit=1)
        if not move:
            raise AccessError('الفاتورة غير متاحة')
        lines = env['account.move.line'].search([
            ('move_id', '=', move.id), ('company_id', '=', company),
            ('display_type', '=', 'product'), ('id', '>', after_id)],
            order='id', limit=51)
        page = lines[:50]
        return dict(company_id=company, invoice=self._sale_history_row(move),
                    untaxed=move.amount_untaxed, tax=move.amount_tax,
                    lines=[dict(id=line.id, name=line.name or line.product_id.display_name or '',
                                unit=line.product_uom_id.name or '', quantity=line.quantity,
                                price=line.price_unit, discount=line.discount,
                                subtotal=line.price_subtotal, total=line.price_total) for line in page],
                    next_after_id=page[-1].id if len(lines) > 50 else None)
