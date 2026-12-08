from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV18Test(unittest.TestCase):
    def test_analytic_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,18):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop'),(2,'Other');
                INSERT INTO account_analytic_plan(id,name) VALUES(1,'Branches'),(2,'Projects');
                INSERT INTO analytic_plan_company_settings VALUES(1,1,'mandatory','2026-12-08'),(1,2,'optional','2026-12-08');
                INSERT INTO account_analytic_account(id,name,plan_id,company_id) VALUES(1,'Branch A',1,1),(2,'Project A',2,1);
                INSERT INTO account_analytic_line(id,name,date,amount,company_id,account_id,analytic_distribution)
                    VALUES(1,'Expense','2026-12-08','-100',1,1,'{"1,2":100}');
                INSERT INTO analytic_line_plan_account VALUES(1,1,1),(1,2,2);
            """)
            self.assertEqual(db.execute('SELECT amount,analytic_distribution FROM account_analytic_line').fetchone(), ('-100','{"1,2":100}'))
            self.assertEqual(db.execute('SELECT count(*) FROM analytic_line_plan_account').fetchone(), (2,))
            self.assertEqual(db.execute('SELECT default_applicability FROM analytic_plan_company_settings ORDER BY company_id').fetchall(), [('mandatory',),('optional',)])
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (18,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
