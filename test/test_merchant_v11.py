from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV11Test(unittest.TestCase):
    def test_pos_and_expiry_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in (7, 8, 9, 10):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO product_template(id,name,available_in_pos,use_expiration_date) VALUES(1,'Milk',1,1);
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
                INSERT INTO stock_lot(id,name,product_id,expiration_date) VALUES(1,'Batch',1,'2027-01-01');
                INSERT INTO pos_config(id,name,company_id) VALUES(1,'Register',1);
                INSERT INTO pos_payment_method(id,name,company_id) VALUES(1,'Cash',1);
                INSERT INTO pos_config_payment_method_rel VALUES(1,1);
                INSERT INTO pos_session(id,config_id,company_id,state) VALUES(1,1,1,'opened');
                INSERT INTO pos_order(id,name,company_id,session_id,amount_total,state) VALUES(1,'POS1',1,1,'12.50','paid');
                INSERT INTO pos_order_line(id,order_id,product_id,name,qty,price_unit) VALUES(1,1,1,'L1','1','12.50');
                INSERT INTO pos_payment(id,pos_order_id,payment_method_id,amount) VALUES(1,1,1,'12.50');
            """)
            self.assertEqual(db.execute('SELECT amount FROM pos_payment').fetchone(), ('12.50',))
            self.assertEqual(db.execute('SELECT expiration_date FROM stock_lot').fetchone(), ('2027-01-01',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (11,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            with self.assertRaises(sqlite3.IntegrityError):
                db.executescript((ASSETS / 'migrate_v10_to_v11.sql').read_text())
