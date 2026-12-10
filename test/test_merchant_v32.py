from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS

class MerchantV32Test(unittest.TestCase):
    def test_expiry_and_traceability(self):
        with closing(sqlite3.connect(':memory:')) as db:
            db.executescript((ASSETS / 'schema_v1.sql').read_text())
            for v in range(1,32):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_currency(id,name) VALUES(1,'YER');
                INSERT INTO res_company(id,name,currency_id) VALUES(1,'Shop',1);
                INSERT INTO product_template(id,name,use_expiration_date,expiration_time) VALUES(1,'Milk',1,7);
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
                INSERT INTO stock_lot(id,name,product_id,company_id,expiration_date,removal_date) VALUES(1,'LOT1',1,1,'2026-12-17','2026-12-15');
                INSERT INTO stock_picking_batch(id,name,company_id,state) VALUES(1,'B1',1,'draft');
                INSERT INTO res_partner(id,name) VALUES(1,'Supplier');
                INSERT INTO stock_lot_partner_rel(lot_id,partner_id) VALUES(1,1);
            """)
            self.assertEqual(db.execute('SELECT expiration_time FROM product_template').fetchone(),(7,))
            self.assertEqual(db.execute('SELECT expiration_date FROM stock_lot').fetchone(),('2026-12-17',))
            self.assertEqual(db.execute('SELECT state FROM stock_picking_batch').fetchone(),('draft',))
            self.assertEqual(db.execute('SELECT partner_id FROM stock_lot_partner_rel').fetchone(),(1,))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(),(32,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(),[])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(),('ok',))
