from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV9Test(unittest.TestCase):
    def test_upgrade_and_company_settings(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            db.executescript((ASSETS / 'migrate_v7_to_v8.sql').read_text())
            db.executescript((ASSETS / 'migrate_v8_to_v9.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'A'),(2,'B');
                INSERT INTO res_partner(id,name) VALUES(1,'Customer');
                INSERT INTO res_partner_company_settings(partner_id,company_id,credit_limit,fetched_at)
                    VALUES(1,1,'100','2026-12-08'),(1,2,'200','2026-12-08');
                INSERT INTO stock_package_type(id,name,max_weight) VALUES(1,'Box','10');
                INSERT INTO stock_package(id,name,package_type_id) VALUES(1,'Box 1',1);
            """)
            self.assertEqual(db.execute('SELECT credit_limit FROM res_partner_company_settings ORDER BY company_id').fetchall(), [('100',),('200',)])
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (9,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v8_to_v9.sql').read_text())
