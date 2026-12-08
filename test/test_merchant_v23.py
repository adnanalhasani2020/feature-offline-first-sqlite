from contextlib import closing
import sqlite3
import unittest
from test_sqlite_schema import ASSETS, ROOT

class MerchantV23Test(unittest.TestCase):
    def test_website_delivery_upgrade(self):
        with closing(sqlite3.connect(':memory:')) as db:
            with closing(sqlite3.connect((ROOT / 'database' / 'matjari_v7.sqlite3').as_uri() + '?mode=ro', uri=True)) as src:
                src.backup(db)
            for v in range(7,23):
                db.executescript((ASSETS / f'migrate_v{v}_to_v{v+1}.sql').read_text())
            db.executescript("""
                INSERT INTO res_company(id,name) VALUES(1,'Shop');
                INSERT INTO website(id,name,company_id) VALUES(1,'Web',1);
                INSERT INTO product_template(id,name,website_id,is_published) VALUES(1,'Delivery',1,1);
                INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
                INSERT INTO product_public_category(id,name,website_id) VALUES(1,'Services',1);
                INSERT INTO product_public_category_product_template_rel VALUES(1,1);
                INSERT INTO delivery_carrier(id,name,product_id,company_id,website_id,fixed_price) VALUES(1,'Local',1,1,1,'500');
                INSERT INTO delivery_price_rule(id,carrier_id,variable,operator,max_value,list_base_price,list_price,variable_factor) VALUES(1,1,'weight','<=','10','500','0','weight');
            """)
            self.assertEqual(db.execute('SELECT fixed_price FROM delivery_carrier').fetchone(), ('500',))
            self.assertEqual(db.execute('PRAGMA user_version').fetchone(), (23,))
            self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
            self.assertEqual(db.execute('PRAGMA integrity_check').fetchone(), ('ok',))
