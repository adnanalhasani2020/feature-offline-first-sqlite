"""Physical cash-count sessions; never posts a difference automatically."""
from odoo import api, fields, models
from odoo.exceptions import AccessError, UserError
from .cash_flow import journal_record
from .edit_data import digest, numeric
from .operations import reader
import re


class MatjariCashCount(models.Model):
    _name='matjari.cash.count'
    _description='Matjari cash count'
    _order='id desc'
    _check_company_auto=True

    company_id=fields.Many2one('res.company',required=True,readonly=True,index=True)
    journal_id=fields.Many2one('account.journal',required=True,readonly=True,check_company=True,index=True)
    account_id=fields.Many2one('account.account',required=True,readonly=True,check_company=True)
    currency_id=fields.Many2one(related='company_id.currency_id',store=True,readonly=True)
    request_key=fields.Char(required=True,readonly=True,copy=False)
    state=fields.Selection([('open','Open'),('closed','Closed')],default='open',required=True,readonly=True,index=True)
    opened_at=fields.Datetime(required=True,readonly=True)
    opened_by=fields.Many2one('res.users',required=True,readonly=True)
    opening_amount=fields.Monetary(required=True,readonly=True)
    opening_book=fields.Monetary(required=True,readonly=True)
    opening_note=fields.Char(readonly=True)
    closed_at=fields.Datetime(readonly=True)
    closed_by=fields.Many2one('res.users',readonly=True)
    closing_amount=fields.Monetary(readonly=True)
    closing_book=fields.Monetary(readonly=True)
    expected_amount=fields.Monetary(readonly=True)
    difference=fields.Monetary(readonly=True)
    closing_note=fields.Char(readonly=True)

    _unique_request=models.Constraint('UNIQUE(company_id,journal_id,request_key)','This cash count request already exists.')

    @api.model
    def _lock(self,journal):
        self.env.cr.execute('SELECT pg_advisory_xact_lock(hashtext(%s))',[f'MATJARI-CASH-COUNT-{journal.company_id.id}-{journal.id}'])

    @api.model
    def _journal(self,journal_id):
        journal=journal_record(self.env,journal_id,physical=True)
        other=reader(self.env,'account.journal').search_count([
            ('company_id','=',self.env.company.id),('id','!=',journal.id),
            ('default_account_id','=',journal.default_account_id.id),('type','in',('cash','bank'))],limit=1)
        if other:
            raise UserError('حساب السيولة مشترك بين دفاتر؛ لا يمكن عزله لجرد صندوق مستقل')
        return journal

    @api.model
    def _book(self,journal):
        domain=[('company_id','=',self.env.company.id),('account_id','=',journal.default_account_id.id),
            ('parent_state','=','posted'),('date','<=',fields.Date.context_today(self))]
        values=reader(self.env,'account.move.line')._read_group(domain,[],['balance:sum'])
        return self.env.company.currency_id.round((values[0][0] or 0) if values else 0)

    @api.model
    def _note(self,note):
        if not isinstance(note,str) or len(note)>200:
            raise UserError('الملاحظة غير صالحة')
        return note.strip()

    @api.model_create_multi
    def create(self,vals_list):
        if len(vals_list)!=1:
            raise UserError('افتح صندوقاً واحداً في كل مرة')
        vals=vals_list[0]
        if set(vals)!={'journal_id','opening_amount','opening_note','request_key'}:
            raise AccessError('حقول فتح الصندوق غير صالحة')
        journal=self._journal(vals['journal_id'])
        self._lock(journal)
        key=vals['request_key']
        if not isinstance(key,str) or not re.fullmatch('[a-f0-9]{32}',key):
            raise UserError('رمز الطلب غير صالح')
        amount=self.env.company.currency_id.round(numeric(vals['opening_amount']))
        note=self._note(vals['opening_note'])
        existing=self.search([('company_id','=',self.env.company.id),('journal_id','=',journal.id),('request_key','=',key)],limit=1)
        if existing:
            return existing
        if self.search_count([('company_id','=',self.env.company.id),('journal_id','=',journal.id),('state','=','open')],limit=1):
            raise UserError('يوجد جرد مفتوح لهذا الصندوق بالفعل')
        clean_context={k:v for k,v in self.env.context.items() if not k.startswith('default_')}
        return super(MatjariCashCount,self.with_context(clean_context)).create([dict(company_id=self.env.company.id,journal_id=journal.id,account_id=journal.default_account_id.id,
            request_key=key,state='open',opened_at=fields.Datetime.now(),opened_by=self.env.uid,
            opening_amount=amount,opening_book=self._book(journal),opening_note=note)])

    def write(self,vals):
        raise AccessError('تعديل سجل الجرد مباشرة غير متاح')

    def unlink(self):
        raise AccessError('حذف سجل الجرد غير متاح')

    def _snapshot(self):
        self.ensure_one()
        self.check_access('read')
        if self.company_id!=self.env.company or self.state!='open':
            raise AccessError('الجرد غير مفتوح أو لا يتبع الشركة')
        journal=self._journal(self.journal_id.id)
        if self.account_id!=journal.default_account_id:
            raise UserError('تغير حساب السيولة؛ راجع المحاسب')
        balance=self._book(journal)
        expected=self.currency_id.round(self.opening_amount+balance-self.opening_book)
        return dict(book=balance,expected=expected,revision=digest(dict(id=self.id,book=balance,
            account=self.account_id.id,opening=self.opening_amount,opening_book=self.opening_book)))

    def _close(self,amount,note,revision):
        self.ensure_one()
        self.check_access('write')
        if self.company_id!=self.env.company:
            raise AccessError('الجرد لا يتبع جهة العمل')
        self._lock(self.journal_id)
        self.invalidate_recordset()
        current=self._snapshot()
        if revision!=current['revision']:
            raise UserError('تغير الرصيد الدفتري؛ أعد مراجعة الجرد')
        amount=self.currency_id.round(numeric(amount))
        note=self._note(note)
        difference=self.currency_id.round(amount-current['expected'])
        if not self.currency_id.is_zero(difference) and not note:
            raise UserError('سجل ملاحظة عند وجود فرق')
        # Bypass this model's direct write block only for the validated close operation.
        # No account.move, payment or automatic adjustment is created.
        super(MatjariCashCount,self).write(dict(state='closed',closed_at=fields.Datetime.now(),
            closed_by=self.env.uid,closing_amount=amount,closing_book=current['book'],
            expected_amount=current['expected'],difference=difference,closing_note=note))
        return self
