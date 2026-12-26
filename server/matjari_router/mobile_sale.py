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


def invoice_amount(value):
    return type(value) in (float,int) and 0<=value<=1e10 and math.isfinite(value)


def invoice_partner(env,customer):
    if type(customer) is not int or customer<=0:
        raise UserError('اختر العميل')
    partner=env['res.partner'].search([('id','=',customer),
        ('company_id','in',[False,env.company.id])],limit=1)
    if not partner:
        raise UserError('اختر العميل')
    return partner


def invoice_pricelist(env,partner):
    if not env['res.groups']._is_feature_enabled('product.group_product_pricelist'):
        return None
    pl=partner.with_company(env.company).property_product_pricelist
    if not pl:
        return None
    if not pl.active or (pl.company_id and pl.company_id!=env.company):
        raise UserError('قائمة أسعار العميل غير متاحة في هذا المتجر')
    # Mobile invoices and their payment proposals use the company currency.
    # A foreign-currency list needs an explicit currency-aware invoice workflow.
    if pl.currency_id!=env.company.currency_id:
        raise UserError('عملة قائمة أسعار العميل مختلفة عن عملة الفاتورة السريعة')
    return pl


def prepare_invoice_lines(env,partner,lines,*,verify_prices=False):
    """Resolve all quantities and prices on the server, without creating records."""
    if not isinstance(lines,list) or not 1<=len(lines)<=100:
        raise UserError('أضف من 1 إلى 100 بند')
    for row in lines:
        if (not isinstance(row,dict) or type(row.get('id')) is not int or row['id']<=0
                or type(row.get('unit')) is not int or row['unit']<=0
                or not invoice_amount(row.get('qty')) or not row['qty']
                or type(row.get('gift')) is not bool
                or (verify_prices and not invoice_amount(row.get('price')))):
            raise UserError('كمية أو وحدة أو سعر غير صالح')
    available=products(env).search([('id','in',list({row['id'] for row in lines})),
        ('sale_ok','=',True),('company_id','in',[False,env.company.id])])
    by_id={p.id:p for p in available}
    quantities={}
    paid_quantities={}
    resolved=[]
    for row in lines:
        p=by_id.get(row['id'])
        if not p:
            raise UserError('الصنف غير متاح')
        u=p.uom_id
        if row['unit']!=u.id:
            u=p.uom_ids.filtered(lambda x:x.id==row['unit']) if 'uom_ids' in p._fields else False
            if not u:
                raise UserError('وحدة غير متاحة')
        qty=row['qty']
        base_qty=u._compute_quantity(qty,p.uom_id,round=False)
        if not math.isfinite(base_qty) or base_qty<=0:
            raise UserError('عامل تحويل الوحدة غير صالح')
        quantities[p.id]=quantities.get(p.id,0)+base_qty
        if not row['gift']:
            paid_quantities[p.id]=paid_quantities.get(p.id,0)+base_qty
        resolved.append((row,p,u))
    for pid,qty in quantities.items():
        p=by_id[pid]
        if not math.isfinite(qty) or qty>1e10:
            raise UserError('الكمية الإجمالية غير صالحة')
        if 'free_qty' in p._fields and p.is_storable and qty>p.free_qty:
            raise UserError('الكمية غير متاحة')
    pl=invoice_pricelist(env,partner)
    now=fields.Datetime.now()
    cache={}
    values=[]
    quoted=[]
    subtotal=0
    for row,p,u in resolved:
        base_price=p.uom_id._compute_price(p.lst_price,u)
        price,rule=base_price,None
        # Combine billable quantities of the same product across all selected units.
        # Gifts consume stock but never count towards a paid quantity threshold.
        if pl and not row['gift']:
            key=(p.id,u.id)
            if key not in cache:
                qty_in_unit=p.uom_id._compute_quantity(paid_quantities[p.id],u,round=False)
                cache[key]=pl._get_product_price_rule(p,qty_in_unit,uom=u,date=now,
                    currency=env.company.currency_id)
            price,rule=cache[key]
        if not invoice_amount(price) or not invoice_amount(base_price):
            raise UserError('سعر الصنف غير صالح')
        if verify_prices and price!=row['price']:
            raise UserError('تغير سعر العميل أو الكمية، راجع الأسعار ثم أعد الحفظ')
        qty=row['qty']
        total=0 if row['gift'] else qty*price
        if not invoice_amount(total) or not invoice_amount(subtotal+total):
            raise UserError('إجمالي الفاتورة غير صالح')
        subtotal+=total
        values.append(dict(product_id=p.id,product_uom_id=u.id,quantity=qty,price_unit=price,
                           discount=100 if row['gift'] else 0))
        quoted.append(dict(id=p.id,unit=u.id,qty=qty,gift=row['gift'],price=price,
            base_price=base_price,rule_id=rule or None))
    return values,quoted,subtotal,pl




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

    @http.route('/matjari_router/v1/sale/preview', type='jsonrpc', auth='user', methods=['POST'])
    def preview(self,company,customer,lines):
        env=scope(company)
        if type(company) is not int or company!=env.company.id or not env['account.move'].has_access('create'):
            raise AccessError('لا تملك صلاحية إعداد الفاتورة')
        partner=invoice_partner(env,customer)
        _,quoted,subtotal,pl=prepare_invoice_lines(env,partner,lines)
        return dict(company_id=company,customer=partner.id,currency=env.company.currency_id.name,
            pricelist=pl.name if pl else '',lines=quoted,subtotal=subtotal)

    @http.route('/matjari_router/v1/sale/draft', type='jsonrpc', auth='user', methods=['POST'])
    def draft(self, company, customer, lines, discount, method, paid, note, token):
        import re
        env=scope(company)
        if (type(company) is not int or company!=env.company.id or type(customer) is not int or not isinstance(lines,list)
                or not 1<=len(lines)<=100 or not invoice_amount(discount) or not invoice_amount(paid)
                or method not in ('cash','credit','partial') or not isinstance(note,str) or len(note)>500
                or not isinstance(token,str) or not re.fullmatch('[0-9a-f]{32}',token)):
            raise UserError('تحقق من بيانات الفاتورة')
        ref=f'MOB-{company}-{env.uid}-{token}'
        env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))',[ref])
        moves=env['account.move'].with_company(env.company)
        old=moves.search([('ref','=',ref),('company_id','=',company),('move_type','=','out_invoice')],limit=1)
        if old:
            return dict(id=old.id,total=old.amount_total,company_id=old.company_id.id,
                customer=old.partner_id.id,currency=old.currency_id.name)
        partner=invoice_partner(env,customer)
        values,_,subtotal,_=prepare_invoice_lines(env,partner,lines,verify_prices=True)
        if discount>subtotal or (method=='partial' and not 0<paid<subtotal-discount):
            raise UserError('راجع الخصم والمقدم')
        for v in values:
            if not v['discount'] and subtotal:
                v['discount']=100*discount/subtotal
        move=moves.create(dict(move_type='out_invoice',company_id=company,partner_id=customer,ref=ref,
            currency_id=env.company.currency_id.id,invoice_line_ids=[Command.create(v) for v in values]))
        from markupsafe import escape
        move.narration=escape(f'{note} | طريقة الدفع المقترحة: {method} | مقدم مقترح: {paid} | لم يسجل قبض')
        return dict(id=move.id,total=move.amount_total,company_id=move.company_id.id,
            customer=move.partner_id.id,currency=move.currency_id.name)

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
