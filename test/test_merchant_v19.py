from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV19Test(unittest.TestCase):
    def test_expense_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,19):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO hr_department(id,name,company_id) VALUES(1,'Sales',1);
                INSERT INTO hr_job(id,name,company_id,department_id) VALUES(1,'Buyer',1,1);
                INSERT INTO hr_employee(id,name,company_id,department_id,job_id,fetched_at)
                    VALUES(1,'Employee',1,1,1,'2026-12-08');
                INSERT INTO product_template(id,name,can_be_expensed) VALUES(1,'Travel',1);
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
                INSERT INTO hr_expense(id,name,company_id,employee_id,product_id,total_amount,payment_mode,state,fetched_at)
                    VALUES(1,'Travel',1,1,1,'125.50','own_account','submitted','2026-12-08');
                INSERT INTO hr_expense_product_job_position_limit(id,product_id,limit_amount) VALUES(1,1,'150');
                INSERT INTO hr_expense_limit_job_rel VALUES(1,1);
            """)
            self.assertEqual(db.execute('SELECT total_amount,payment_mode FROM hr_expense').fetchone(), ('125.50','own_account'))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (19,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
