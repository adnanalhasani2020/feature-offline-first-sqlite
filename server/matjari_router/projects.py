"""Personal project onboarding. Never changes Odoo user groups or company access."""
import re

from odoo import api, fields, http, models
from odoo.exceptions import AccessError, UserError
from odoo.http import request


ACTIVITIES = ('grocery', 'retail', 'wholesale', 'restaurant', 'services', 'other')


def checked_id(value):
    if type(value) is not int or not 1 <= value <= 2147483647:
        raise UserError('معرف غير صالح')
    return value


def clean_project(name, activity):
    if (not isinstance(name, str) or not 1 <= len(name.strip()) <= 100
            or any(ord(char) < 32 for char in name)
            or not isinstance(activity, str) or activity not in ACTIVITIES):
        raise UserError('راجع اسم المشروع ونشاطه')
    return name.strip(), activity


def valid_request_key(key):
    if not isinstance(key, str) or not re.fullmatch(r'[0-9a-f]{32}', key):
        raise UserError('معرف الطلب غير صالح')
    return key


def eligible_company(owner, company, reviewer):
    """Link only an already provisioned company. No grant of native privileges."""
    if (not owner.active or not owner._is_internal() or not company.active
            or company.id not in owner.company_ids.ids
            or company.id not in reviewer.company_ids.ids):
        return False
    return (owner.has_group('base.group_system')
            or ('matjari_account_manager_ids' in company._fields
                and owner.id in company.matjari_account_manager_ids.ids))


class ProjectOnboarding(models.Model):
    _name = 'matjari.project.onboarding'
    _description = 'Personal Matjari project and company onboarding'
    _order = 'id desc'

    name = fields.Char(required=True)
    activity = fields.Selection([(key, key) for key in ACTIVITIES], required=True)
    owner_id = fields.Many2one('res.users', required=True, index=True, ondelete='restrict')
    request_key = fields.Char(required=True, readonly=True)
    state = fields.Selection([
        ('pending', 'Pending'), ('linked', 'Linked'), ('cancelled', 'Cancelled'), ('rejected', 'Rejected'),
    ], default='pending', required=True, index=True, readonly=True)
    company_id = fields.Many2one('res.company', readonly=True, ondelete='restrict')
    reviewer_id = fields.Many2one('res.users', readonly=True, ondelete='restrict')
    reviewed_at = fields.Datetime(readonly=True)
    _unique_request = models.Constraint('UNIQUE(owner_id, request_key)', 'Project request already exists.')
    _unique_company = models.Constraint('UNIQUE(company_id)', 'This company is already linked to a project.')

    # Intentionally no model ACLs: all access is restricted to the scoped methods below.
    @api.model
    def _actor(self):
        actor = self.env.user.sudo().with_context({})
        if not actor.active or actor._is_public():
            raise AccessError('الحساب غير متاح')
        return actor

    @api.model
    def _verified(self, actor):
        return bool(self.env['matjari.phone.identity'].sudo().with_context({}).search_count([
            ('user_id', '=', actor.id)
        ]))

    @api.model
    def _records(self):
        return self.sudo().with_context({})

    @api.model
    def _reviewer(self):
        actor = self._actor()
        if not actor.has_group('base.group_system'):
            raise AccessError('مراجعة المشاريع خاصة بمسؤول المنصة')
        return actor

    def _summary(self, review=False):
        self.ensure_one()
        result = dict(id=self.id, name=self.name, activity=self.activity, state=self.state,
                      company_id=self.company_id.id or None)
        if review:
            result['owner'] = self.owner_id.name
        elif self.state == 'linked':
            owner = self.owner_id
            company = self.company_id
            # Re-evaluate the native company role on every read; never trust a past approval.
            result['can_manage_accounts'] = bool(company and eligible_company(owner, company, owner))
        return result

    @api.model
    def _page(self, before=None, review=False):
        actor = self._reviewer() if review else self._actor()
        domain = [('state', '=', 'pending')] if review else [('owner_id', '=', actor.id)]
        if before is not None:
            domain.append(('id', '<', checked_id(before)))
        rows = self._records().search(domain, limit=51, order='id desc')
        return {'rows': [row._summary(review=review) for row in rows[:50]],
                'next': rows[49].id if len(rows) > 50 else None,
                **({} if review else {'verified': self._verified(actor),
                   'can_review': actor.has_group('base.group_system')})}

    @api.model
    def _create_project(self, name, activity, request_key):
        actor = self._actor()
        if not self._verified(actor):
            raise AccessError('وثّق رقم حسابك الحالي أولاً')
        name, activity = clean_project(name, activity)
        key = valid_request_key(request_key)
        records = self._records()
        # A retry after losing the HTTP response must not create another project.
        existing = records.search([('owner_id', '=', actor.id), ('request_key', '=', key)], limit=1)
        if existing:
            if existing.name != name or existing.activity != activity:
                raise UserError('هذا الطلب مرتبط ببيانات أخرى')
            return existing._summary()
        if records.search_count([('owner_id', '=', actor.id), ('state', '=', 'pending')]) >= 10:
            raise UserError('لديك عشرة مشاريع قيد التجهيز. تابع الطلبات الموجودة أولاً.')
        record = records.create({'owner_id': actor.id, 'name': name, 'activity': activity,
                                 'request_key': key})
        return record._summary()

    @api.model
    def _pending(self, project, owner=None):
        domain = [('id', '=', checked_id(project))]
        if owner is not None:
            domain.append(('owner_id', '=', owner.id))
        record = self._records().search(domain, limit=1)
        if not record:
            raise AccessError('المشروع غير متاح')
        self.env.cr.execute('SELECT id FROM matjari_project_onboarding WHERE id = %s FOR UPDATE', [record.id])
        record.invalidate_recordset()
        if record.state != 'pending':
            raise UserError('تغيرت حالة المشروع. حدّث القائمة.')
        return record

    @api.model
    def _cancel_project(self, project):
        actor = self._actor()
        if not self._verified(actor):
            raise AccessError('وثّق حسابك الحالي أولاً')
        record = self._pending(project, owner=actor)
        record.write({'state': 'cancelled'})
        return record._summary()

    @api.model
    def _candidate_companies(self, project):
        reviewer = self._reviewer()
        record = self._records().search([('id', '=', checked_id(project)), ('state', '=', 'pending')], limit=1)
        if not record:
            raise AccessError('المشروع غير متاح')
        owner = record.owner_id
        if not self._verified(owner):
            return {'rows': []}
        linked = self._records().search([('company_id', 'in', reviewer.company_ids.ids)]).company_id.ids
        return {'rows': [{'id': company.id, 'name': company.name}
                         for company in reviewer.company_ids
                         if company.id not in linked
                         and eligible_company(owner, company, reviewer)]}

    @api.model
    def _review(self, project, decision, company=None):
        reviewer = self._reviewer()
        if not isinstance(decision, str) or decision not in ('link', 'reject'):
            raise UserError('إجراء غير صالح')
        record = self._pending(project)
        values = {'reviewer_id': reviewer.id, 'reviewed_at': fields.Datetime.now()}
        if decision == 'link':
            company = self.env['res.company'].sudo().with_context({}).browse(checked_id(company)).exists()
            if (not company or not self._verified(record.owner_id)
                    or not eligible_company(record.owner_id, company, reviewer)):
                raise AccessError('جهّز صلاحيات صاحب الحساب على المنشأة أولاً')
            if self._records().search_count([('company_id', '=', company.id)]):
                raise UserError('المنشأة مرتبطة بمشروع آخر')
            values.update(state='linked', company_id=company.id)
        else:
            if company is not None:
                raise UserError('إجراء غير صالح')
            values['state'] = 'rejected'
        record.write(values)
        return record._summary(review=True)


class ProjectAPI(http.Controller):
    @http.route('/matjari_router/v1/projects', type='jsonrpc', auth='user', methods=['POST'])
    def projects(self, before=None):
        return request.env['matjari.project.onboarding']._page(before)

    @http.route('/matjari_router/v1/projects/create', type='jsonrpc', auth='user', methods=['POST'])
    def create_project(self, name, activity, request_key):
        return request.env['matjari.project.onboarding']._create_project(name, activity, request_key)

    @http.route('/matjari_router/v1/projects/cancel', type='jsonrpc', auth='user', methods=['POST'])
    def cancel_project(self, project):
        return request.env['matjari.project.onboarding']._cancel_project(project)

    @http.route('/matjari_router/v1/projects/review', type='jsonrpc', auth='user', methods=['POST'])
    def projects_review(self, before=None):
        return request.env['matjari.project.onboarding']._page(before, review=True)

    @http.route('/matjari_router/v1/projects/candidates', type='jsonrpc', auth='user', methods=['POST'])
    def project_candidates(self, project):
        return request.env['matjari.project.onboarding']._candidate_companies(project)

    @http.route('/matjari_router/v1/projects/decision', type='jsonrpc', auth='user', methods=['POST'])
    def project_decision(self, project, decision, company=None):
        return request.env['matjari.project.onboarding']._review(project, decision, company)
