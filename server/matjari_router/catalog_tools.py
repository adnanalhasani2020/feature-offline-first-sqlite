"""Company-scoped native pricelist offers, product identifiers and manual stock rules."""
from datetime import datetime,time,timedelta,timezone
from zoneinfo import ZoneInfo
import re

from odoo import http, fields
from odoo.exceptions import AccessError, UserError
from .operations import company_env, reader, resource_id, query_args
from .edit_data import digest, numeric, check_date, assert_write

PREFIX='/matjari_router/v1/catalog_tools/'
BARCODE=re.compile(r'^[A-Za-z0-9-]{0,64}$')
CODE=re.compile(r'^[A-Za-z0-9./-]{0,64}$')


def guard(env,record,tag):
    assert_write(record)
    env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))',[f'MATJARI-{tag}-{env.company.id}-{record.id}'])
    record.invalidate_recordset()
    assert_write(record)


def page(model,domain,before):
    if before:
        domain=domain+[('id','<',before)]
    rows=model.search(domain,order='id desc',limit=26)
    return rows[:25], rows[24].id if len(rows)>25 else None


def product_domain(company,owned=False,stock=False):
    return [('company_id','=',company)] if owned else [
        ('company_id','in',(False,company)),('is_storable' if stock else 'sale_ok','=',True)]


def product_record(env,product_id,owned=False,stock=False):
    model=reader(env,'product.product')
    r=model.search(product_domain(env.company.id,owned,stock)+[('id','=',resource_id(product_id))],limit=1)
    if not r:
        raise AccessError('الصنف غير متاح')
    return r


def product_row(r,company):
    vals=dict(id=r.id,name=r.display_name,code=r.default_code or '',barcode=r.barcode or '',
        unit=r.uom_id.name,owned=r.company_id.id==company)
    return dict(vals,revision=digest(vals),editable=vals['owned'] and r.has_access('write'))


def feature(env):
    return env['res.groups']._is_feature_enabled('product.group_product_pricelist')


def pricelist(env,pricelist_id):
    pl=reader(env,'product.pricelist').search([('id','=',resource_id(pricelist_id)),
        ('company_id','=',env.company.id),('active','=',True)],limit=1)
    if not pl:
        raise AccessError('قائمة الأسعار غير متاحة أو مشتركة')
    return pl


def pl_row(pl):
    return dict(id=pl.id,name=pl.name,currency=pl.currency_id.name)


def user_tz(env):
    try:
        return ZoneInfo(env.user.tz or 'UTC')
    except (ValueError,KeyError):
        return ZoneInfo('UTC')


def boundaries(env,start,end):
    a,b=check_date(start),check_date(end)
    if not 0<=(b-a).days<=366:
        raise UserError('حدد فترة عرض صحيحة لا تتجاوز 367 يوماً')
    tz=user_tz(env)
    first=datetime.combine(a,time.min,tzinfo=tz).astimezone(timezone.utc).replace(tzinfo=None)
    last=(datetime.combine(b+timedelta(days=1),time.min,tzinfo=tz).astimezone(timezone.utc)-timedelta(seconds=1)).replace(tzinfo=None)
    return first,last


def day(env,value):
    if not value:
        return ''
    return value.replace(tzinfo=timezone.utc).astimezone(user_tz(env)).date().isoformat()


def editable_rule(item,env):
    if (item.applied_on!='0_product_variant' or not item.product_id or item.uom_id
        or item.compute_price not in ('fixed','discount') or item.base!='list_price'
        or any((item.price_round,item.price_surcharge,item.price_min_margin,item.price_max_margin))
        or not item.date_start or not item.date_end or not item.has_access('write')):
        return False
    try:
        return boundaries(env,day(env,item.date_start),day(env,item.date_end))==(item.date_start,item.date_end)
    except UserError:
        return False


def rule_row(item,env):
    now=fields.Datetime.now()
    status='upcoming' if item.date_start and item.date_start>now else 'expired' if item.date_end and item.date_end<now else 'current'
    data=dict(id=item.id,name=item.name,product_id=item.product_id.id or None,
        product=item.product_id.display_name or item.product_tmpl_id.display_name or item.name,
        mode=item.compute_price,price_label=item.price or '',value=item.fixed_price if item.compute_price=='fixed' else item.price_discount,
        minimum=item.min_quantity,start=day(env,item.date_start),end=day(env,item.date_end),
        active_now=status=='current',
        editable=editable_rule(item,env))
    return dict(data,period_status=status,revision=digest(dict(data,active_now=None,dates=(item.date_start,item.date_end))))


def unit_quantity(env,value):
    number=numeric(value)
    digits=env['decimal.precision'].precision_get('Product Unit')
    if round(number,digits)!=number:
        raise UserError('الكمية تتجاوز دقة الوحدة في أودو')
    return number


def warehouse(env,warehouse_id):
    r=reader(env,'stock.warehouse').search([('id','=',resource_id(warehouse_id)),('company_id','=',env.company.id)],limit=1)
    if not r or not r.lot_stock_id:
        raise AccessError('المستودع غير متاح')
    return r


def stock_row(r):
    data=dict(id=r.id,product_id=r.product_id.id,name=r.product_id.display_name,warehouse=r.warehouse_id.name,
        location=r.location_id.display_name,unit=r.product_id.uom_id.name,
        minimum=r.product_min_qty,maximum=r.product_max_qty,trigger=r.trigger,active=r.active)
    return dict(data,revision=digest(data),on_hand=r.qty_on_hand,forecast=r.qty_forecast,to_order=r.qty_to_order,
        editable=r.trigger=='manual' and r.has_access('write'))


class CatalogTools(http.Controller):
    @http.route(PREFIX+'products',type='jsonrpc',auth='user',methods=['POST'])
    def products(self,company,query='',before_id=None,kind='sale',missing_barcode=False):
        env=company_env(company)
        query=query_args(query,before_id)
        if kind not in ('sale','stock','barcode'):
            raise UserError('نوع البحث غير صالح')
        if type(missing_barcode) is not bool or (missing_barcode and kind!='barcode'):
            raise UserError('مرشح الباركود غير صالح')
        domain=product_domain(company,owned=kind=='barcode',stock=kind=='stock')
        if missing_barcode:
            domain.append(('barcode','=',False))
        if query:
            domain+=['|','|',('name','ilike',query),('default_code','ilike',query),('barcode','=',query)]
        rows,next_id=page(reader(env,'product.product'),domain,before_id)
        return dict(company_id=company,rows=[product_row(r,company) for r in rows],next_before_id=next_id)

    @http.route(PREFIX+'barcode/save',type='jsonrpc',auth='user',methods=['POST'])
    def save_barcode(self,company,product_id,code,barcode,revision):
        env=company_env(company)
        if not isinstance(code,str) or not CODE.fullmatch(code) or not isinstance(barcode,str) or not BARCODE.fullmatch(barcode):
            raise UserError('الرمز أو الباركود غير صالح')
        r=product_record(env,product_id,owned=True)
        env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))',[f'MATJARI-BARCODE-COMPANY-{company}'])
        guard(env,r,'BARCODE')
        if r.company_id.id!=company or revision!=product_row(r,company)['revision']:
            raise UserError('تغير الصنف؛ أعد تحميله')
        if barcode and reader(env,'product.product').with_context(active_test=False).search_count([
            ('id','!=',r.id),('company_id','in',(False,company)),('barcode','=',barcode)],limit=1):
            raise UserError('الباركود مستخدم لصنف آخر')
        # Native product barcode constraints still apply.
        r.write(dict(default_code=code or False,barcode=barcode or False))
        return dict(company_id=company,**product_row(r,company))

    @http.route(PREFIX+'pricelists',type='jsonrpc',auth='user',methods=['POST'])
    def lists(self,company,query='',before_id=None):
        env=company_env(company)
        query=query_args(query,before_id)
        domain=[('company_id','=',company),('active','=',True)]
        if query:domain.append(('name','ilike',query))
        rows,next_id=page(reader(env,'product.pricelist'),domain,before_id)
        return dict(company_id=company,enabled=feature(env),timezone=str(user_tz(env)),
            rows=[pl_row(r) for r in rows],next_before_id=next_id)

    @http.route(PREFIX+'pricelist/create',type='jsonrpc',auth='user',methods=['POST'])
    def create_list(self,company,name):
        env=company_env(company)
        if not feature(env):
            raise UserError('فعّل قوائم الأسعار في إعدادات أودو أولاً')
        if not isinstance(name,str) or not name.strip() or len(name)>100:
            raise UserError('أدخل اسم القائمة')
        name=name.strip()
        model=reader(env,'product.pricelist')
        env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))',[f'MATJARI-PRICELIST-{company}'])
        existing=model.search([('company_id','=',company),('name','=',name)],limit=1)
        if existing:
            if existing.currency_id!=env.company.currency_id:
                raise UserError('يوجد اسم مماثل بعملة أخرى')
            return dict(company_id=company,**pl_row(existing))
        fallback=model.search([('company_id','in',(False,company)),('active','=',True),('country_group_ids','=',False)],order='sequence,id',limit=1)
        if not fallback:
            raise UserError('حدد قائمة أسعار افتراضية في أودو قبل إنشاء قائمة إضافية')
        last=model.search([('company_id','in',(False,company)),('active','=',True)],order='sequence desc,id desc',limit=1)
        if last.sequence>=2147483646:
            raise UserError('لا يمكن إنشاء تسلسل آخر للقوائم')
        row=model.create(dict(name=name,company_id=company,currency_id=env.company.currency_id.id,sequence=last.sequence+1))
        return dict(company_id=company,**pl_row(row))

    @http.route(PREFIX+'rules',type='jsonrpc',auth='user',methods=['POST'])
    def rules(self,company,pricelist_id,before_id=None):
        env=company_env(company)
        query_args('',before_id)
        pl=pricelist(env,pricelist_id)
        rows,next_id=page(reader(env,'product.pricelist.item'),[('pricelist_id','=',pl.id)],before_id)
        return dict(company_id=company,pricelist_id=pl.id,currency=pl.currency_id.name,timezone=str(user_tz(env)),enabled=feature(env),
            rows=[rule_row(r,env) for r in rows],next_before_id=next_id)

    @http.route(PREFIX+'rule/save',type='jsonrpc',auth='user',methods=['POST'])
    def save_rule(self,company,pricelist_id,product_id,mode,value,minimum,start,end,rule_id=None,revision=None):
        env=company_env(company)
        if not feature(env):
            raise UserError('ميزة قوائم الأسعار غير مفعلة')
        pl=pricelist(env,pricelist_id)
        product=product_record(env,product_id)
        if mode not in ('fixed','discount'):
            raise UserError('طريقة التسعير غير صالحة')
        value=numeric(value)
        minimum=unit_quantity(env,minimum)
        if mode=='discount' and (value>100 or round(value,2)!=value):
            raise UserError('الخصم بين صفر و100 وبدقة منزلتين')
        a,b=boundaries(env,start,end)
        guard(env,pl,'PRICELIST-RULE')
        if pl.company_id.id!=company or not pl.active:
            raise AccessError('تغيرت قائمة الأسعار')
        model=reader(env,'product.pricelist.item')
        overlap=[('pricelist_id','=',pl.id),('product_id','=',product.id),('min_quantity','=',minimum),
            ('uom_id','=',False),'|',('date_start','=',False),('date_start','<=',b),
            '|',('date_end','=',False),('date_end','>=',a)]
        vals=dict(pricelist_id=pl.id,product_tmpl_id=product.product_tmpl_id.id,product_id=product.id,
            applied_on='0_product_variant',compute_price=mode,base='list_price',min_quantity=minimum,
            date_start=a,date_end=b,fixed_price=value if mode=='fixed' else 0,price_discount=value if mode=='discount' else 0)
        if rule_id is not None:
            row=model.search([('id','=',resource_id(rule_id)),('pricelist_id','=',pl.id)],limit=1)
            if not row or not editable_rule(row,env) or row.product_id!=product or revision!=rule_row(row,env)['revision']:
                raise UserError('تغير العرض أو نوعه؛ أعد تحميله')
            if model.search_count(overlap+[('id','!=',row.id)],limit=1):
                raise UserError('يتداخل العرض مع قاعدة أخرى لنفس الحد الأدنى')
            row.write(vals)
        else:
            row=model.search(overlap,limit=1)
            if row:
                old=rule_row(row,env)
                if not (editable_rule(row,env) and old['mode']==mode and old['value']==value and old['start']==start and old['end']==end):
                    raise UserError('يوجد عرض متداخل لنفس الصنف والحد الأدنى')
            else:
                row=model.create(vals)
        return dict(company_id=company,pricelist_id=pl.id,**rule_row(row,env))

    @http.route(PREFIX+'price/preview',type='jsonrpc',auth='user',methods=['POST'])
    def preview_price(self,company,pricelist_id,product_id,quantity,day_value):
        env=company_env(company)
        pl=pricelist(env,pricelist_id)
        product=product_record(env,product_id)
        quantity=unit_quantity(env,numeric(quantity,positive=True))
        a,b=boundaries(env,day_value,day_value)
        # Evaluate at local noon; result is native price before taxes.
        price,rule=pl._get_product_price_rule(product,quantity,date=a+(b-a)/2)
        return dict(company_id=company,pricelist_id=pl.id,product_id=product.id,
            currency=pl.currency_id.name,unit=product.uom_id.name,price=price,rule_id=rule or None,
            quantity=quantity,day=day_value,subtotal=pl.currency_id.round(price*quantity))

    @http.route(PREFIX+'customer/pricelist',type='jsonrpc',auth='user',methods=['POST'])
    def customer_pricelist(self,company,account_id,pricelist_id=None,revision=None,confirmed=False):
        env=company_env(company)
        if not feature(env):
            raise UserError('ميزة قوائم الأسعار غير مفعلة')
        service=env['matjari.merchant.account'].with_context({})
        service._manager(company)
        account=service._records().search([('id','=',resource_id(account_id)),('company_id','=',company),('state','=','active')],limit=1)
        if not account:
            raise AccessError('الحساب التجاري غير متاح')
        # Existing relationship guard narrows access; actual contact write is native, without sudo.
        partner=reader(env,'res.partner').search([('id','=',account.partner_id.id)],limit=1)
        if not partner or partner.parent_id or partner.is_company:
            raise AccessError('يرجى إدارة قائمة جهة الاتصال التجارية من أودو')
        values=dict(company_id=company,account_id=account.id,current=partner.property_product_pricelist.name or '',
            current_id=partner.property_product_pricelist.id or None,assigned=partner.specific_property_product_pricelist.id or None)
        old=digest(values)
        if pricelist_id is None:
            return dict(values,revision=old)
        if confirmed is not True:
            raise UserError('أكد تغيير قائمة أسعار العميل')
        pl=pricelist(env,pricelist_id)
        account._lock()
        guard(env,partner,'CUSTOMER-PRICE')
        account.invalidate_recordset()
        now=dict(values,current=partner.property_product_pricelist.name or '',
            current_id=partner.property_product_pricelist.id or None,assigned=partner.specific_property_product_pricelist.id or None)
        if account.state!='active' or account.partner_id.id!=partner.id or revision!=digest(now):
            raise UserError('تغير الحساب أو قائمة الأسعار؛ أعد المراجعة')
        partner.write({'property_product_pricelist':pl.id})
        if partner.property_product_pricelist!=pl:
            raise UserError('لم تتأكد قائمة أسعار العميل')
        return dict(company_id=company,account_id=account.id,current=pl.name,current_id=pl.id,assigned=partner.specific_property_product_pricelist.id or None)

    @http.route(PREFIX+'warehouses',type='jsonrpc',auth='user',methods=['POST'])
    def warehouses(self,company,before_id=None):
        env=company_env(company)
        query_args('',before_id)
        rows,next_id=page(reader(env,'stock.warehouse'),[('company_id','=',company)],before_id)
        return dict(company_id=company,rows=[dict(id=r.id,name=r.name) for r in rows],next_before_id=next_id)

    @http.route(PREFIX+'reorder',type='jsonrpc',auth='user',methods=['POST'])
    def reorder(self,company,warehouse_id,query='',before_id=None,low=False):
        env=company_env(company)
        w=warehouse(env,warehouse_id)
        query=query_args(query,before_id)
        if type(low) is not bool:
            raise UserError('فلتر غير صالح')
        domain=[('company_id','=',company),('warehouse_id','=',w.id)]
        if query:domain.append(('product_id.name','ilike',query))
        if low:domain += [('active','=',True),('qty_to_order','>',0)]
        rows,next_id=page(reader(env,'stock.warehouse.orderpoint').with_context(active_test=False),domain,before_id)
        return dict(company_id=company,warehouse_id=w.id,rows=[stock_row(r) for r in rows],next_before_id=next_id)

    @http.route(PREFIX+'reorder/save',type='jsonrpc',auth='user',methods=['POST'])
    def save_reorder(self,company,warehouse_id,product_id,minimum,maximum,active=True,rule_id=None,revision=None):
        env=company_env(company)
        w=warehouse(env,warehouse_id)
        product=product_record(env,product_id,stock=True)
        minimum,maximum=unit_quantity(env,minimum),unit_quantity(env,maximum)
        if maximum<minimum or type(active) is not bool:
            raise UserError('الحد الأعلى يجب ألا يقل عن الحد الأدنى')
        model=reader(env,'stock.warehouse.orderpoint').with_context(active_test=False)
        env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))',[f'MATJARI-REORDER-{company}-{w.id}-{product.id}'])
        if rule_id is not None:
            row=model.search([('id','=',resource_id(rule_id)),('company_id','=',company),
                ('warehouse_id','=',w.id),('product_id','=',product.id)],limit=1)
            if not row:
                raise AccessError('القاعدة غير متاحة')
            row.invalidate_recordset()
            if row.trigger!='manual' or revision!=stock_row(row)['revision']:
                raise UserError('تغيرت القاعدة أو هي قاعدة تلقائية')
            row.write(dict(product_min_qty=minimum,product_max_qty=maximum,active=active))
        else:
            row=model.search([('company_id','=',company),('location_id','=',w.lot_stock_id.id),('product_id','=',product.id)],limit=1)
            if row:
                if row.trigger!='manual' or row.product_min_qty!=minimum or row.product_max_qty!=maximum or row.active!=active:
                    raise UserError('يوجد حد مخزون لهذا الصنف والموقع؛ عدله من السجل إن كان يدوياً')
            else:
                row=model.create(dict(company_id=company,warehouse_id=w.id,location_id=w.lot_stock_id.id,
                    product_id=product.id,trigger='manual',product_min_qty=minimum,product_max_qty=maximum,active=active))
        return dict(company_id=company,warehouse_id=w.id,**stock_row(row))
