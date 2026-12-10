from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS

class MerchantV31Test(unittest.TestCase):
    def make_v30(self, db):
        db.executescript((ASSETS / 'schema_v1.sql').read_text())
        for v in range(1,30):
            db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())

    def test_prune_projects_preserve_retail(self):
        with closing(sqlite3.connect(':memory:')) as db:
            self.make_v30(db)
            db.execute("INSERT INTO product_template(id,name) VALUES(1,'Rice')")
            db.commit()
            db.executescript((ASSETS / 'migrate_v30_to_v31.sql').read_text())
            tables = {r[0] for r in db.execute("SELECT name FROM sqlite_master WHERE type='table'")}
            self.assertFalse(any(t.startswith('project_') for t in tables))
            self.assertNotIn('task_dependencies_rel',tables)
            self.assertTrue({'pos_order','hr_employee','hr_expense','account_analytic_line','stock_quant','sale_order','purchase_order','outbox'} <= tables)
            self.assertEqual(db.execute('SELECT name FROM product_template WHERE id=1').fetchone(), ('Rice',))
            for t, removed in {"account_analytic_line":["project_id","task_id","parent_task_id","milestone_id","readonly_timesheet","encoding_uom_id","is_so_line_edited","allow_billable"],"sale_order_line":["project_id","task_id"],"product_template":["project_id","project_template_id","task_template_id","service_tracking"]}.items():
                self.assertFalse(set(removed) & {r[1] for r in db.execute(f'PRAGMA table_info({t})')})
            for t in tables:
                self.assertTrue(all(r[2] in tables for r in db.execute(f'PRAGMA foreign_key_list("{t}")')))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (31,))

    def test_project_data_blocks_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            self.make_v30(db)
            db.execute("INSERT INTO project_tags(id,name) VALUES(1,'Existing')")
            db.commit()
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v30_to_v31.sql').read_text())
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (30,))
            self.assertEqual(db.execute('SELECT name FROM project_tags').fetchone(), ('Existing',))
