from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS

class MerchantV34Test(unittest.TestCase):
    def test_credit_and_terms_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            db.executescript((ASSETS / 'schema_v1.sql').read_text())
            for v in range(1,33):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_currency(id,name) VALUES(1,'YER');
                INSERT INTO res_company(id,name,currency_id) VALUES(1,'Shop',1);
                INSERT INTO res_partner(id,name) VALUES(1,'Buyer');
                INSERT INTO res_partner_company_settings(partner_id,company_id,credit_limit,fetched_at) VALUES(1,1,'10000','2026-12-10');
                INSERT INTO account_payment_term(id,name,sequence,company_id) VALUES(1,'Thirty days',1,1);
            """)
            db.execute('UPDATE res_partner_company_settings SET property_payment_term_id=1, property_supplier_payment_term_id=1 WHERE partner_id=1')
            db.commit()
            db.executescript((ASSETS / 'migrate_v33_to_v34.sql').read_text())
            db.execute('UPDATE account_payment_term SET display_on_invoice=1,currency_id=1 WHERE id=1')
            db.commit()
            self.assertEqual(db.execute('SELECT credit_limit,property_payment_term_id,property_supplier_payment_term_id FROM res_partner_company_settings').fetchone(),('10000',1,1))
            self.assertEqual(db.execute('SELECT display_on_invoice,currency_id FROM account_payment_term').fetchone(),(1,1))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(),(34,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(),[])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(),('ok',))
            db.execute('UPDATE res_partner_company_settings SET property_payment_term_id=999')
            with self.assertRaises(sqlite3.IntegrityError):
                db.commit()
            db.rollback()
