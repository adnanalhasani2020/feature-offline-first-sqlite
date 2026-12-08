from contextlib import closing
import sqlite3
import unittest

from test_sqlite_schema import ASSETS, ROOT, schema


class InventorySchemaTest(unittest.TestCase):
    def test_count_and_tracking_upgrade(self):
        db = sqlite3.connect(':memory:')
        self.addCleanup(db.close)
        def template(version):
            path = ROOT / 'database' / f'matjari_v{version}.sqlite3'
            return closing(sqlite3.connect(path.as_uri() + '?mode=ro', uri=True))

        with template(5) as previous:
            previous.backup(db)
        db.executescript("""
            INSERT INTO sync_cursor(model) VALUES('stock.quant'),('product.template'),('stock.move');
            INSERT INTO product_template(id,name,is_storable) VALUES(1,'Coffee',1),(2,'Meter',1),(3,'Rice',1);
            INSERT INTO product_product(id,product_tmpl_id) VALUES(1,1),(2,2),(3,3);
            INSERT INTO stock_location(id,name) VALUES(1,'Shelf');
            INSERT INTO stock_lot(id,product_id,name) VALUES(1,1,'LOT-A'),(2,2,'SN-01');
            INSERT INTO stock_quant(id,product_id,location_id,lot_id,quantity,reserved_quantity,fetched_at)
                VALUES(1,1,1,1,'7','2','2026-12-08'),(2,2,1,2,'1','0','2026-12-08'),
                      (3,3,1,NULL,'3','0','2026-12-08');
        """)
        migration = (ASSETS / 'migrate_v5_to_v6.sql').read_text()
        db.executescript(migration)
        self.assertEqual(db.execute('SELECT model FROM sync_cursor').fetchall(), [('stock.move',)])
        self.assertEqual(db.execute('SELECT inventory_quantity_set FROM stock_quant WHERE id=1').fetchone(), (None,))
        with template(6) as saved:
            self.assertEqual(schema(db), schema(saved))
            self.assertEqual(saved.execute('PRAGMA user_version').fetchone(), (6,))
            self.assertEqual(saved.execute('PRAGMA integrity_check').fetchall(), [('ok',)])
        db.executescript("""
            UPDATE product_template SET tracking='lot' WHERE id=1;
            UPDATE product_template SET tracking='serial' WHERE id=2;
            UPDATE stock_quant SET inventory_quantity_set=0,inventory_quantity='0',inventory_diff_quantity='0';
            UPDATE stock_quant SET inventory_quantity_set=1,inventory_diff_quantity='-7',
                inventory_date='2026-12-09',user_id=12,is_outdated=0 WHERE id=1;
        """)
        rows = db.execute("""SELECT t.tracking,l.name,q.inventory_quantity_set,q.inventory_quantity,
                   q.inventory_diff_quantity,q.quantity,q.reserved_quantity FROM stock_quant q
            JOIN product_product p ON p.id=q.product_id JOIN product_template t ON t.id=p.product_tmpl_id
            LEFT JOIN stock_lot l ON l.id=q.lot_id ORDER BY q.id""").fetchall()
        self.assertEqual(rows, [('lot','LOT-A',1,'0','-7','7','2'),
                                ('serial','SN-01',0,'0','0','1','0'),
                                (None,None,0,'0','0','3','0')])
        with self.assertRaises(sqlite3.IntegrityError), db:
            db.execute('UPDATE stock_quant SET inventory_quantity_set=2 WHERE id=1')
        with self.assertRaises(sqlite3.IntegrityError):
            db.executescript(migration)
        self.assertEqual(db.execute('PRAGMA foreign_key_check').fetchall(), [])
