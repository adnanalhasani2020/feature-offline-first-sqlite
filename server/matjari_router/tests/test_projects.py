from odoo.exceptions import AccessError
from odoo.tests import TransactionCase, tagged


@tagged('post_install', '-at_install')
class TestPersonalProjects(TransactionCase):
    def _user(self, name, number, internal=False):
        user = self.env['res.users'].create({
            'name': name, 'login': name,
            'group_ids': [(6, 0, [self.env.ref('base.group_user' if internal else 'base.group_portal').id])],
        })
        if number:
            self.env['matjari.phone.identity'].sudo()._bind(user, number, 'sms')
        return user

    def test_same_account_creates_multiple_projects_with_no_access_grants(self):
        owner = self._user('project-owner', '+967700000211')
        other = self._user('project-other', '+967700000212')
        unverified = self._user('project-unverified', None)
        service = self.env['matjari.project.onboarding']
        groups, companies = owner.group_ids.ids, owner.company_ids.ids
        first = service.with_user(owner)._create_project('First', 'retail', 'a' * 32)
        self.assertEqual(first, service.with_user(owner)._create_project('First', 'retail', 'a' * 32))
        second = service.with_user(owner)._create_project('Second', 'grocery', 'b' * 32)
        self.assertNotEqual(first['id'], second['id'])
        self.assertEqual({row['id'] for row in service.with_user(owner)._page()['rows']}, {first['id'], second['id']})
        self.assertEqual(service.with_user(other)._page()['rows'], [])
        with self.assertRaises(AccessError):
            service.with_user(other)._cancel_project(first['id'])
        with self.assertRaises(AccessError):
            service.with_user(owner)._page(review=True)
        with self.assertRaises(AccessError):
            service.with_user(other)._review(first['id'], 'link', self.env.company.id)
        with self.assertRaises(AccessError):
            service.with_user(unverified)._create_project('Denied', 'retail', 'c' * 32)
        with self.assertRaises(AccessError):
            service.with_user(owner).browse(first['id']).check_access('write')
        self.assertEqual(service.with_user(owner)._cancel_project(first['id'])['state'], 'cancelled')
        self.assertEqual(service.browse(second['id']).state, 'pending')
        self.assertEqual(owner.group_ids.ids, groups)
        self.assertEqual(owner.company_ids.ids, companies)

    def test_link_requires_preexisting_company_scope_and_delegation(self):
        company = self.env.company
        if 'matjari_account_manager_ids' not in company._fields:
            self.skipTest('Merchant accounts not installed')
        owner = self._user('project-delegate', '+967700000213', internal=True)
        reviewer = self.env.ref('base.user_admin')
        company = reviewer.company_id
        owner.write({'company_id': company.id, 'company_ids': [(6, 0, [company.id])]})
        service = self.env['matjari.project.onboarding']
        row = service.with_user(owner)._create_project('Delegated', 'retail', 'd' * 32)
        with self.assertRaises(AccessError):
            service.with_user(reviewer)._review(row['id'], 'link', company.id)
        company.sudo().write({'matjari_account_manager_ids': [(4, owner.id)]})
        groups = owner.group_ids.ids
        linked = service.with_user(reviewer)._review(row['id'], 'link', company.id)
        self.assertEqual(linked['company_id'], company.id)
        self.assertTrue(service.with_user(owner)._page()['rows'][0]['can_manage_accounts'])
        self.assertFalse(owner.has_group('base.group_system'))
        self.assertEqual(owner.group_ids.ids, groups)
        company.sudo().write({'matjari_account_manager_ids': [(3, owner.id)]})
        self.assertFalse(service.with_user(owner)._page()['rows'][0]['can_manage_accounts'])
