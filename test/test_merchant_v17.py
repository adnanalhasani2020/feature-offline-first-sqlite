from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV17Test(unittest.TestCase):
    def test_scoped_properties_and_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,16):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'A'),(2,'B');
                INSERT INTO res_partner(id,name) VALUES(1,'Customer');
                INSERT INTO account_payment_term(id,name,company_id,sequence) VALUES(1,'Cash',1,1),(2,'Credit',2,1);
                UPDATE res_partner SET property_payment_term_id=1 WHERE id=1;
                INSERT INTO res_partner_company_settings(partner_id,company_id,fetched_at) VALUES(1,1,'2026-12-08'),(1,2,'2026-12-08');
            """)
            db.executescript((ASSETS / 'migrate_v16_to_v17.sql').read_text())
            self.assertEqual(db.execute('SELECT property_payment_term_id FROM res_partner_company_settings').fetchall(), [(None,),(None,)])
            self.assertEqual(db.execute('SELECT property_payment_term_id FROM res_partner').fetchone(), (1,))
            db.executescript("""
                UPDATE res_partner_company_settings SET property_payment_term_id=company_id;
                INSERT INTO crm_team(id,name,company_id) VALUES(1,'Sales',1);
                INSERT INTO sale_order(id,name,company_id,partner_id,partner_invoice_id,partner_shipping_id,date_order,team_id)
                    VALUES(1,'S1',1,1,1,1,'2026-12-08',1);
            """)
            self.assertEqual(db.execute('SELECT property_payment_term_id FROM res_partner_company_settings ORDER BY company_id').fetchall(), [(1,),(2,)])
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (17,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
