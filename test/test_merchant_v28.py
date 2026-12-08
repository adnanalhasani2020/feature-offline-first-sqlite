from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV28Test(unittest.TestCase):
    def test_retail_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,28):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO barcode_nomenclature(id,name) VALUES(1,'Retail');
                INSERT INTO barcode_rule(id,name,barcode_nomenclature_id,sequence,pattern,type) VALUES(1,'Weighted',1,1,'21.....{NNDDD}','weight');
                INSERT INTO res_company(id,name,nomenclature_id) VALUES(1,'Shop',1);
                INSERT INTO product_base_unit(id,name) VALUES(1,'kg');
                INSERT INTO uom_uom(id,name) VALUES(1,'Piece'),(2,'Box');
                INSERT INTO product_template(id,name,uom_id,base_unit_id,base_unit_count,invoice_policy) VALUES(1,'Rice',1,1,'1','order');
                INSERT INTO product_product(id,product_tmpl_id,barcode,lst_price) VALUES(1,1,'0012345678905','500');
                INSERT INTO product_uom(id,product_id,uom_id,barcode,company_id) VALUES(1,1,2,'0001234567890',1);
            """)
            self.assertEqual(db.execute('SELECT barcode FROM product_uom').fetchone(), ('0001234567890',))
            self.assertEqual(db.execute('SELECT base_unit_count FROM product_template').fetchone(), ('1',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (28,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
