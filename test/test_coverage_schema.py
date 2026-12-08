from contextlib import closing
import sqlite3
import unittest

from test_sqlite_schema import ASSETS, ROOT, schema


class CoverageMigrationTest(unittest.TestCase):
    def setUp(self):
        self.db = sqlite3.connect(':memory:')
        self.addCleanup(self.db.close)
        self.migration = (ASSETS / 'migrate_v6_to_v7.sql').read_text()
        with self.template(6) as source:
            source.backup(self.db)

    def template(self, version):
        path = ROOT / 'database' / f'matjari_v{version}.sqlite3'
        return closing(sqlite3.connect(path.as_uri() + '?mode=ro', uri=True))

    def test_recover_incomplete_old_quant(self):
        db = self.db
        db.executescript("""
            INSERT INTO product_template(id,name) VALUES(1,'Tea');
            INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
            INSERT INTO stock_location(id,name) VALUES(1,'Shelf');
            INSERT INTO stock_quant(id,product_id,location_id,package_id,owner_id,quantity,reserved_quantity,fetched_at)
                VALUES(1,1,1,8,9,'7.00','0','2026-12-08');
        """)
        before = db.execute('SELECT * FROM stock_quant').fetchall()
        with self.assertRaises(sqlite3.IntegrityError):
            db.executescript(self.migration)
        self.assertEqual(db.execute('pragma user_version').fetchone(), (6,))
        self.assertEqual(db.execute('SELECT * FROM stock_quant').fetchall(), before)
        db.executescript("INSERT INTO stock_package(id,name) VALUES(8,'Box'); INSERT INTO res_partner(id,name) VALUES(9,'Owner');")
        db.executescript(self.migration)
        self.assertEqual(db.execute('SELECT * FROM stock_quant').fetchall(), before)
        for field in ['package_id','owner_id']:
            with self.assertRaises(sqlite3.IntegrityError), db:
                db.execute(f'UPDATE stock_quant SET {field}=99')
        with self.template(7) as saved:
            self.assertEqual(schema(saved), schema(db))
            self.assertEqual(saved.execute('PRAGMA integrity_check').fetchone(), ('ok',))
            self.assertEqual(saved.execute('PRAGMA user_version').fetchone(), (7,))

    def test_merchant_relations(self):
        db = self.db
        db.executescript(self.migration)
        db.executescript("""
            INSERT INTO res_country(id,name,code) VALUES(1,'Yemen','YE');
            INSERT INTO res_partner(id,name,commercial_partner_id,country_id) VALUES(1,'Merchant',1,1),(2,'Branch',1,1);
            INSERT INTO res_currency(id,name) VALUES(1,'USD');
            INSERT INTO res_currency_rate(id,name,currency_id,rate) VALUES(1,'2026-12-08',1,'1.2500');
            INSERT INTO product_template(id,name) VALUES(1,'Shirt');
            INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1);
            INSERT INTO product_attribute(id,name,create_variant,display_type) VALUES(1,'Color','always','color');
            INSERT INTO product_attribute_value(id,attribute_id,name) VALUES(2,1,'Blue');
            INSERT INTO product_template_attribute_line(id,product_tmpl_id,attribute_id) VALUES(3,1,1);
            INSERT INTO product_template_attribute_value(id,attribute_line_id,product_attribute_value_id) VALUES(4,3,2);
            INSERT INTO product_variant_combination VALUES(1,4);
            INSERT INTO res_company(id,name) VALUES(1,'Merchant');
            INSERT INTO account_fiscal_position(id,name,company_id,country_id) VALUES(1,'Local',1,1);
            INSERT INTO account_tax_group(id,name,company_id) VALUES(1,'Group',1);
            INSERT INTO account_tax(id,name,company_id,tax_group_id,type_tax_use,amount_type,amount,sequence)
                VALUES(1,'T',1,1,'sale','percent','5',1);
            INSERT INTO account_fiscal_position_account_tax_rel VALUES(1,1);
            INSERT INTO account_tax_repartition_line(id,tax_id,factor_percent,repartition_type,document_type)
                VALUES(1,1,'100','tax','invoice'),(2,1,'100','tax','refund');
            INSERT INTO uom_uom(id,name) VALUES(1,'Unit');
            INSERT INTO stock_location(id,name) VALUES(1,'Shelf'),(2,'Scrap');
            INSERT INTO stock_move(id,company_id,product_id,uom_id,product_uom_qty,location_id,location_dest_id,date,is_scrap)
                VALUES(1,1,1,1,'1',1,2,'2026-12-08',1);
            INSERT INTO stock_scrap_reason_tag(id,name) VALUES(1,'Broken');
            INSERT INTO stock_move_stock_scrap_reason_tag_rel VALUES(1,1);
        """)
        variant = db.execute("""SELECT v.name FROM product_variant_combination c
            JOIN product_template_attribute_value t ON t.id=c.product_template_attribute_value_id
            JOIN product_attribute_value v ON v.id=t.product_attribute_value_id WHERE c.product_product_id=1""").fetchone()
        self.assertEqual(variant, ('Blue',))
        self.assertEqual(db.execute('SELECT rate FROM res_currency_rate').fetchone(), ('1.2500',))
        with self.assertRaises(sqlite3.IntegrityError), db:
            db.execute("INSERT INTO res_currency_rate(id,name,currency_id,rate) VALUES(2,'2026-12-08',1,'2')")
        self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
