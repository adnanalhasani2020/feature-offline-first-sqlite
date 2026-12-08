import sqlite3
import unittest
from contextlib import closing

from test_sqlite_schema import ASSETS, ROOT, schema


class SupplierSchemaTest(unittest.TestCase):
    def test_upgrade_and_supplier_terms(self):
        db = sqlite3.connect(':memory:')
        self.addCleanup(db.close)
        def template(version):
            path = ROOT / 'database' / f'matjari_v{version}.sqlite3'
            return closing(sqlite3.connect(path.as_uri() + '?mode=ro', uri=True))

        with template(4) as previous:
            previous.backup(db)
        db.executescript("""
            INSERT INTO sync_cursor(model,last_server_id) VALUES('product.template',8),('account.move',7);
            INSERT INTO res_company(id,name) VALUES(1,'Shop');
            INSERT INTO res_currency(id,name) VALUES(1,'YER');
            INSERT INTO res_partner(id,name) VALUES(1,'Vendor A'),(2,'Vendor B');
            INSERT INTO uom_uom(id,name) VALUES(1,'Box');
            INSERT INTO product_template(id,name) VALUES(1,'Coffee'),(2,'Tea');
            INSERT INTO product_product(id,product_tmpl_id) VALUES(3,1),(4,2);
        """)
        migration = (ASSETS / 'migrate_v4_to_v5.sql').read_text()
        db.executescript(migration)
        self.assertEqual(db.execute('SELECT model,last_server_id FROM sync_cursor').fetchall(), [('account.move',7)])
        with template(5) as saved:
            self.assertEqual(schema(db), schema(saved))
            self.assertEqual(saved.execute('PRAGMA user_version').fetchone(), (5,))
            self.assertEqual(saved.execute('PRAGMA integrity_check').fetchone(), ('ok',))
        db.executescript("""
            INSERT INTO product_supplierinfo(id,partner_id,product_tmpl_id,product_id,uom_id,currency_id,min_qty,price,delay)
                VALUES(1,1,1,NULL,1,1,'1','9000',2),(2,1,1,NULL,1,1,'10','8200',2),
                      (3,2,1,3,1,1,'1','8500',3);
            INSERT INTO account_tax_group(id,name,company_id) VALUES(1,'VAT',1);
            INSERT INTO account_tax(id,name,company_id,tax_group_id,type_tax_use,amount_type,amount,sequence)
                VALUES(1,'Sale',1,1,'sale','percent','5',1),(2,'Purchase',1,1,'purchase','percent','3',1);
            INSERT INTO product_taxes_rel VALUES(1,1);
            INSERT INTO product_supplier_taxes_rel VALUES(1,2);
        """)
        offers = db.execute('SELECT partner_id,product_id,min_qty,price FROM product_supplierinfo ORDER BY id').fetchall()
        self.assertEqual(offers, [(1,None,'1','9000'), (1,None,'10','8200'), (2,3,'1','8500')])
        taxes = db.execute("""SELECT s.tax_id,p.tax_id FROM product_taxes_rel s
            JOIN product_supplier_taxes_rel p USING(prod_id) WHERE prod_id=1""").fetchall()
        self.assertEqual(taxes, [(1,2)])
        self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
        with self.assertRaises(sqlite3.IntegrityError), db:
            db.execute('UPDATE product_supplierinfo SET product_id=4 WHERE id=3')
        with self.assertRaises(sqlite3.IntegrityError), db:
            db.execute("UPDATE product_supplierinfo SET date_start='2026-12-08', date_end='2026-12-01' WHERE id=1")
        with self.assertRaises(sqlite3.IntegrityError):
            db.executescript(migration)
