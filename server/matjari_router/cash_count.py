from odoo import http
from odoo.exceptions import AccessError, UserError
from .operations import company_env, reader, query_args, resource_id
from .cash_flow import journal_record

PREFIX='/matjari_router/v1/cash/count/'


def count_row(record):
    return dict(id=record.id,state=record.state,journal=record.journal_id.name,journal_id=record.journal_id.id,
        currency=record.currency_id.name,opened_at=str(record.opened_at),opened_by=record.opened_by.name,
        opening_amount=record.opening_amount,opening_book=record.opening_book,opening_note=record.opening_note or '',
        closed_at=str(record.closed_at) if record.closed_at else None,closed_by=record.closed_by.name or '',
        closing_amount=record.closing_amount,closing_book=record.closing_book,expected_amount=record.expected_amount,
        difference=record.difference,closing_note=record.closing_note or '')


def count_record(env,record_id):
    r=reader(env,'matjari.cash.count').search([('id','=',resource_id(record_id)),
        ('company_id','=',env.company.id)],limit=1)
    if not r:
        raise AccessError('سجل الجرد غير متاح')
    return r


class CashCount(http.Controller):
    @http.route(PREFIX+'list',type='jsonrpc',auth='user',methods=['POST'])
    def list_counts(self,company,journal_id,before_id=None):
        env=company_env(company)
        journal=journal_record(env,journal_id,physical=True)
        query_args('',before_id)
        model=reader(env,'matjari.cash.count')
        domain=[('company_id','=',company),('journal_id','=',journal.id)]
        open_count=model.search(domain+[('state','=','open')],limit=1)
        if before_id:
            domain.append(('id','<',before_id))
        rows=model.search(domain,order='id desc',limit=26)
        page=rows[:25]
        return dict(company_id=company,journal_id=journal.id,currency=env.company.currency_id.name,
            open_id=open_count.id or None,rows=[count_row(r) for r in page],
            next_before_id=page[-1].id if len(rows)>25 else None)

    @http.route(PREFIX+'open',type='jsonrpc',auth='user',methods=['POST'])
    def open_count(self,company,journal_id,amount,note,token):
        env=company_env(company)
        record=reader(env,'matjari.cash.count').create(dict(journal_id=journal_id,opening_amount=amount,
            opening_note=note,request_key=token))
        return dict(company_id=company,**count_row(record))

    @http.route(PREFIX+'preview',type='jsonrpc',auth='user',methods=['POST'])
    def preview(self,company,record_id):
        r=count_record(company_env(company),record_id)
        out=dict(company_id=company,**count_row(r))
        if r.state=='open':
            out.update(r._snapshot())
        return out

    @http.route(PREFIX+'close',type='jsonrpc',auth='user',methods=['POST'])
    def close(self,company,record_id,amount,note,revision,confirmed=False):
        if confirmed is not True:
            raise UserError('يتطلب إغلاق الجرد تأكيداً صريحاً')
        r=count_record(company_env(company),record_id)
        r._close(amount,note,revision)
        return dict(company_id=company,**count_row(r))
