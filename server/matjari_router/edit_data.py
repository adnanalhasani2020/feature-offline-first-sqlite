"""Bounded native draft editors; no posting, payment, confirmation or sudo on business records."""
from datetime import date, datetime, time
from hashlib import sha256
import json
import math
import re

from odoo import http, Command, fields
from odoo.http import request
from odoo.exceptions import AccessError, UserError
from .operations import company_env, reader, resource_id, query_args, document_model

PREFIX = '/matjari_router/v1/edit/'
TOKEN = re.compile(r'^[a-f0-9]{32}$')
ADDRESS_FIELDS = ('street', 'street2', 'city', 'zip')
VENDOR_FIELDS = ('name', 'phone', 'email', 'street', 'city')
MARKERS = {'purchase': 'MOB-PUR-', 'bill': 'MOB-BILL-'}


def clean(values, keys, required=()):
    if not isinstance(values, dict) or set(values) != set(keys):
        raise UserError('حقول غير صالحة')
    result = {}
    for key in keys:
        value = values[key]
        if not isinstance(value, str) or len(value) > (254 if key == 'email' else 200):
            raise UserError('قيمة غير صالحة')
        result[key] = value.strip()
        if key in required and not result[key]:
            raise UserError('أكمل الحقول المطلوبة')
    return result


def digest(payload):
    return sha256(json.dumps(payload, sort_keys=True, default=str, ensure_ascii=False).encode()).hexdigest()


def numeric(value, *, positive=False):
    if type(value) not in (int,float) or not math.isfinite(value) or value < 0 or value > 1e9 or (positive and value == 0):
        raise UserError('الكمية أو السعر غير صالح')
    return value


def check_date(value):
    try:
        x = date.fromisoformat(value)
        if x.isoformat() != value or not 1900 <= x.year <= 2100:
            raise ValueError()
        return x
    except (ValueError, TypeError):
        raise UserError('حدد تاريخاً صحيحاً')


def make_marker(env, prefix, token):
    if not isinstance(token,str) or not TOKEN.fullmatch(token):
        raise UserError('رمز الطلب غير صالح')
    marker = f'{prefix}{env.company.id}-{env.uid}-{token}'
    env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))', [marker])
    return marker


def assert_write(record):
    if not record.has_access('write'):
        raise AccessError('ليس لديك صلاحية التعديل')


def lock_record(record, table):
    assert_write(record)
    # Trusted constant table names only; lock before reading the revision again.
    if table not in ('res_partner','purchase_order','account_move'):
        raise AccessError('نوع غير صالح')
    record.env.cr.execute(f'SELECT id FROM {table} WHERE id=%s FOR UPDATE', [record.id])
    record.invalidate_recordset()
    assert_write(record)


def vendor_search(env):
    return reader(env,'res.partner'), [('supplier_rank','>',0),('company_id','in',(False,env.company.id))]


def vendor_payload(partner):
    values = {key: partner[key] or '' for key in VENDOR_FIELDS}
    return dict(id=partner.id,values=values,revision=digest(values),
                editable=partner.company_id == partner.env.company and partner.has_access('write'))


def personal_partner():
    user = request.env.user
    # Portal users usually cannot write res.partner directly. This narrow
    # self-service path accepts no partner id, identity or login fields.
    partner = user.partner_id.sudo()
    if not partner or partner.is_company or partner.parent_id or partner.user_ids.filtered('active').ids != [user.id]:
        raise AccessError('العنوان الشخصي غير متاح لهذا الحساب')
    return partner


def address_payload(partner):
    values = {key:partner[key] or '' for key in ADDRESS_FIELDS}
    values.update(country_id=partner.country_id.id or None, region_id=partner.state_id.id or None)
    return dict(values=values, country=partner.country_id.name or '', region=partner.state_id.name or '',
                revision=digest(values))


def document_guard(record, kind):
    prefix = MARKERS[kind]
    marker = record.origin if kind=='purchase' else record.invoice_origin
    if record.currency_id != record.company_id.currency_id:
        raise AccessError('هذا المحرر يدعم عملة الشركة فقط')
    if record.state != 'draft' or not marker or not marker.startswith(prefix+str(record.company_id.id)+'-'):
        raise AccessError('يسمح بتحرير المسودات اليدوية المنشأة من متجري فقط')
    lines = record.order_line if kind=='purchase' else record.invoice_line_ids
    if len(lines)>50 or any(line.display_type not in (False,'product') for line in lines):
        raise AccessError('المستند يتضمن بنوداً لا يدعم المحرر تعديلها')
    for line in lines:
        if ('discount' in line._fields and line.discount) or ('is_downpayment' in line._fields and line.is_downpayment):
            raise AccessError('المستند يتضمن خصومات أو دفعات لا يدعمها هذا المحرر')
        if not line.product_id or any(field in line._fields and line[field] for field in ('purchase_line_id','invoice_lines','move_ids','sale_line_ids')):
            raise AccessError('المستند مرتبط بعمليات أخرى')
    return lines


def document_payload(record,kind):
    lines=document_guard(record,kind)
    rows=[]
    for line in lines:
        unit_field='product_uom_id' if 'product_uom_id' in line._fields else 'product_uom'
        rows.append(dict(line_id=line.id,product_id=line.product_id.id,name=line.product_id.display_name,
            unit=line[unit_field].name or '',quantity=line.product_qty if kind=='purchase' else line.quantity,
            price=line.price_unit))
    if kind=='purchase':
        day=next((str(line.date_planned.date()) for line in lines if line.date_planned), str(fields.Date.context_today(record)))
    else:
        day=str(record.invoice_date or fields.Date.context_today(record))
    values=dict(vendor=record.partner_id.id,vendor_name=record.partner_id.display_name,
                reference=(record.partner_ref if kind=='purchase' else record.ref) or '',currency=record.currency_id.name,
                day=day,lines=rows)
    return dict(id=record.id,kind=kind,values=values,revision=digest(values))


class EditData(http.Controller):
    @http.route(PREFIX+'address',type='jsonrpc',auth='user',methods=['POST'])
    def address(self):
        return address_payload(personal_partner())

    @http.route(PREFIX+'address/save',type='jsonrpc',auth='user',methods=['POST'])
    def save_address(self,values,country_id,region_id,revision):
        p=personal_partner()
        # Only the authenticated user's own isolated personal contact is writable.
        locked_id=p.id
        lock_record(p,'res_partner')
        p=personal_partner()
        if p.id!=locked_id:
            raise AccessError('تغيرت جهة الاتصال')
        if revision!=address_payload(p)['revision']:
            raise UserError('تغير العنوان؛ أعد تحميله')
        vals=clean(values,ADDRESS_FIELDS,('street','city'))
        country=request.env['res.country'].search([('id','=',resource_id(country_id))],limit=1)
        if not country:
            raise UserError('الدولة غير متاحة')
        region=request.env['res.country.state']
        if region_id is not None:
            region=region.search([('id','=',resource_id(region_id)),('country_id','=',country.id)],limit=1)
            if not region:
                raise UserError('المنطقة لا تتبع الدولة')
        vals.update(country_id=country.id,state_id=region.id or False)
        p.write(vals)
        return address_payload(p)

    @http.route(PREFIX+'places',type='jsonrpc',auth='user',methods=['POST'])
    def places(self,query='',before_id=None,country_id=None):
        query=query_args(query,before_id)
        model=request.env['res.country' if country_id is None else 'res.country.state']
        domain=[] if country_id is None else [('country_id','=',resource_id(country_id))]
        if query:
            domain.append(('name','ilike',query))
        if before_id:
            domain.append(('id','<',before_id))
        rows=model.search(domain,order='id desc',limit=26)
        page=rows[:25]
        return dict(rows=[dict(id=r.id,name=r.name) for r in page],
                    next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'options',type='jsonrpc',auth='user',methods=['POST'])
    def options(self,company,kind,query='',before_id=None):
        env=company_env(company)
        query=query_args(query,before_id)
        if kind=='vendor':
            model,domain=vendor_search(env)
        elif kind=='product':
            model=reader(env,'product.product')
            domain=[('purchase_ok','=',True),('company_id','in',(False,company))]
        else:
            raise UserError('نوع البحث غير صالح')
        if query:
            domain.append(('display_name','ilike',query))
        if before_id:
            domain.append(('id','<',before_id))
        rows=model.search(domain,order='id desc',limit=26)
        page=rows[:25]
        result=[]
        for row in page:
            item=dict(id=row.id,name=row.display_name)
            if kind=='product':
                unit=row.uom_po_id if 'uom_po_id' in row._fields and row.uom_po_id else row.uom_id
                item.update(unit=unit.name)
            result.append(item)
        return dict(company_id=company,currency=env.company.currency_id.name,rows=result,next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'vendor',type='jsonrpc',auth='user',methods=['POST'])
    def vendor(self,company,vendor_id):
        env=company_env(company)
        model,domain=vendor_search(env)
        row=model.search(domain+[('id','=',resource_id(vendor_id))],limit=1)
        if not row:
            raise AccessError('المورد غير متاح')
        return dict(company_id=company,**vendor_payload(row))

    @http.route(PREFIX+'vendor/save',type='jsonrpc',auth='user',methods=['POST'])
    def save_vendor(self,company,values,token,vendor_id=None,revision=None):
        env=company_env(company)
        model,domain=vendor_search(env)
        vals=clean(values,VENDOR_FIELDS,('name',))
        if vendor_id is None:
            marker=make_marker(env,'MOB-VENDOR-',token)
            row=model.search([('company_id','=',company),('ref','=',marker)],limit=1)
            if not row:
                row=model.create(dict(vals,company_id=company,supplier_rank=1,ref=marker))
        else:
            row=model.search(domain+[('id','=',resource_id(vendor_id)),('company_id','=',company)],limit=1)
            if not row:
                raise AccessError('المورد المشترك أو غير المتاح لا يمكن تعديله من هذا المتجر')
            lock_record(row,'res_partner')
            if row.company_id.id!=company or revision!=vendor_payload(row)['revision']:
                raise UserError('تغيرت بيانات المورد؛ أعد التحميل')
            row.write(vals)
        return dict(company_id=company,**vendor_payload(row))

    @http.route(PREFIX+'document',type='jsonrpc',auth='user',methods=['POST'])
    def document(self,company,kind,document_id):
        env=company_env(company)
        model,domain=document_model(env,kind)
        row=model.search(domain+[('id','=',resource_id(document_id))],limit=1)
        if not row:
            raise AccessError('المستند غير متاح')
        assert_write(row)
        return dict(company_id=company,**document_payload(row,kind))

    @http.route(PREFIX+'document/save',type='jsonrpc',auth='user',methods=['POST'])
    def save_document(self,company,kind,vendor,reference,day,lines,token,document_id=None,revision=None):
        env=company_env(company)
        model,domain=document_model(env,kind)
        purchase=kind=='purchase'
        marker_field='origin' if purchase else 'invoice_origin'
        header=clean({'ref':reference},('ref',))
        selected_date=check_date(day)
        if not isinstance(lines,list) or not 1<=len(lines)<=50:
            raise UserError('أضف من بند إلى 50 بنداً')
        partners,partner_domain=vendor_search(env)
        partner=partners.search(partner_domain+[('id','=',resource_id(vendor))],limit=1)
        if not partner:
            raise AccessError('المورد غير متاح')
        product_model=reader(env,'product.product')
        line_model=reader(env,'purchase.order.line' if purchase else 'account.move.line')
        unit_field='product_uom_id' if 'product_uom_id' in line_model._fields else 'product_uom'
        commands=[]
        updates=[]
        used=set()
        existing=None
        if document_id is not None:
            existing=model.search(domain+[('id','=',resource_id(document_id))],limit=1)
            if not existing:
                raise AccessError('المستند غير متاح')
            lock_record(existing,'purchase_order' if purchase else 'account_move')
            if existing.company_id.id!=company or revision!=document_payload(existing,kind)['revision']:
                raise UserError('تغير المستند؛ أعد تحميله')
            if existing.partner_id!=partner:
                raise UserError('لا يمكن تغيير مورد مسودة موجودة من هذا المحرر')
            existing_lines={line.id:line for line in document_guard(existing,kind)}
        for line in lines:
            if not isinstance(line,dict) or set(line) not in ({'product_id','quantity','price'},{'product_id','quantity','price','line_id'}):
                raise UserError('بند غير صالح')
            product=product_model.search([('id','=',resource_id(line['product_id'])),('purchase_ok','=',True),
                ('company_id','in',(False,company))],limit=1)
            if not product:
                raise AccessError('صنف شراء غير متاح')
            unit=product.uom_po_id if 'uom_po_id' in product._fields and product.uom_po_id else product.uom_id
            qty=numeric(line['quantity'],positive=True)
            price=numeric(line['price'])
            vals=dict(product_id=product.id,name=product.display_name,price_unit=price)
            vals[unit_field]=unit.id
            if purchase:
                vals.update(product_qty=qty,date_planned=fields.Datetime.to_string(datetime.combine(selected_date,time.min)))
            else:
                vals.update(quantity=qty)
            if 'line_id' in line:
                line_id=resource_id(line['line_id'])
                if existing is None or line_id in used or line_id not in existing_lines or existing_lines[line_id].product_id!=product:
                    raise UserError('البند لا يتبع هذه المسودة')
                used.add(line_id)
                change={'price_unit':price,'product_qty' if purchase else 'quantity':qty}
                if purchase:
                    change['date_planned']=vals['date_planned']
                updates.append(Command.update(line_id,change))
            else:
                commands.append(Command.create(vals))
        vals=dict(partner_id=partner.id)
        if purchase:
            vals.update(partner_ref=header['ref'],order_line=commands)
        else:
            vals.update(ref=header['ref'],invoice_date=selected_date,invoice_line_ids=commands)
        if document_id is None:
            marker=make_marker(env,MARKERS[kind],token)
            row=model.search(domain+[(marker_field,'=',marker)],limit=1)
            if not row:
                vals.update(company_id=company,currency_id=env.company.currency_id.id)
                vals[marker_field]=marker
                if not purchase:
                    vals['move_type']='in_invoice'
                row=model.create(vals)
        else:
            row=existing
            deletes=[Command.delete(line_id) for line_id in existing_lines if line_id not in used]
            vals['order_line' if purchase else 'invoice_line_ids']=[*updates,*deletes,*commands]
            row.write(vals)
        return dict(company_id=company,id=row.id,state=row.state)
