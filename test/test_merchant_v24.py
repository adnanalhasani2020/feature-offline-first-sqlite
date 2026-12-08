from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV24Test(unittest.TestCase):
    def test_payment_transaction_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,24):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_currency(id,name) VALUES(1,'YER');
                INSERT INTO res_company(id,name,currency_id) VALUES(1,'Shop',1);
                INSERT INTO payment_provider(id,name,company_id,is_live,support_refund) VALUES(1,'Provider',1,1,'partial');
                INSERT INTO payment_method(id,name,code,provider_id) VALUES(1,'Card','card',1);
                INSERT INTO payment_currency_rel VALUES(1,1);
                INSERT INTO payment_transaction(id,provider_id,company_id,payment_method_id,reference,amount,currency_id,state,operation,is_live,fetched_at)
                    VALUES(1,1,1,1,'TX1','100.00',1,'done','online_direct',1,'2026-12-08');
                INSERT INTO payment_transaction(id,provider_id,company_id,payment_method_id,reference,amount,currency_id,state,operation,is_live,source_transaction_id,fetched_at)
                    VALUES(2,1,1,1,'RF1','-25.00',1,'done','refund',1,1,'2026-12-08');
            """)
            self.assertEqual(db.execute('SELECT amount,source_transaction_id FROM payment_transaction WHERE id=2').fetchone(), ('-25.00',1))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (24,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
