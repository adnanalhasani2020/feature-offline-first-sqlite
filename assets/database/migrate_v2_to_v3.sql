-- Read-only Odoo document snapshots, one cache_scope per file as in v2.
-- Source revision and import contract: README.md.
-- Apply once to v2. The caller must roll back on any error.
PRAGMA foreign_keys = ON;
BEGIN IMMEDIATE;

-- A direct invocation against an empty or differently versioned file must fail.
CREATE TEMP TABLE matjari_v3_precondition (version INTEGER NOT NULL CHECK (version = 2));
INSERT OR ROLLBACK INTO matjari_v3_precondition SELECT user_version FROM pragma_user_version;
DROP TABLE matjari_v3_precondition;



CREATE TABLE stock_picking_type (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    code TEXT NOT NULL,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    warehouse_id INTEGER REFERENCES stock_warehouse(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    default_location_src_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    default_location_dest_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    return_picking_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED,
    active INTEGER CHECK (active IN (0, 1)),
    write_date TEXT
);

CREATE TABLE stock_package (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    location_id INTEGER REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    owner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    parent_package_id INTEGER REFERENCES stock_package(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE stock_picking (
    id INTEGER PRIMARY KEY,
    name TEXT,
    origin TEXT,
    company_id INTEGER REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    picking_type_id INTEGER NOT NULL REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED,
    partner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    location_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    location_dest_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    state TEXT,
    scheduled_date TEXT,
    date_done TEXT,
    backorder_id INTEGER REFERENCES stock_picking(id) DEFERRABLE INITIALLY DEFERRED,
    return_id INTEGER REFERENCES stock_picking(id) DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE stock_move (
    id INTEGER PRIMARY KEY,
    picking_id INTEGER REFERENCES stock_picking(id) DEFERRABLE INITIALLY DEFERRED,
    picking_type_id INTEGER REFERENCES stock_picking_type(id) DEFERRABLE INITIALLY DEFERRED,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    product_id INTEGER NOT NULL REFERENCES product_product(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    uom_id INTEGER NOT NULL REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
    product_uom_qty TEXT NOT NULL,
    quantity TEXT,
    quantity_product_uom TEXT,
    location_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    location_dest_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    date TEXT NOT NULL,
    state TEXT,
    picked INTEGER CHECK (picked IN (0, 1)),
    is_inventory INTEGER CHECK (is_inventory IN (0, 1)),
    is_scrap INTEGER CHECK (is_scrap IN (0, 1)),
    origin_returned_move_id INTEGER REFERENCES stock_move(id) DEFERRABLE INITIALLY DEFERRED,
    sale_line_id INTEGER REFERENCES sale_order_line(id) DEFERRABLE INITIALLY DEFERRED,
    purchase_line_id INTEGER REFERENCES purchase_order_line(id) ON DELETE SET NULL DEFERRABLE INITIALLY DEFERRED,
    write_date TEXT
);

CREATE TABLE stock_move_line (
    id INTEGER PRIMARY KEY,
    picking_id INTEGER REFERENCES stock_picking(id) DEFERRABLE INITIALLY DEFERRED,
    move_id INTEGER REFERENCES stock_move(id) DEFERRABLE INITIALLY DEFERRED,
    company_id INTEGER NOT NULL REFERENCES res_company(id) DEFERRABLE INITIALLY DEFERRED,
    product_id INTEGER REFERENCES product_product(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    uom_id INTEGER NOT NULL REFERENCES uom_uom(id) DEFERRABLE INITIALLY DEFERRED,
    quantity TEXT,
    quantity_product_uom TEXT,
    picked INTEGER CHECK (picked IN (0, 1)),
    lot_id INTEGER REFERENCES stock_lot(id) DEFERRABLE INITIALLY DEFERRED,
    lot_name TEXT,
    package_id INTEGER REFERENCES stock_package(id) DEFERRABLE INITIALLY DEFERRED,
    result_package_id INTEGER REFERENCES stock_package(id) DEFERRABLE INITIALLY DEFERRED,
    owner_id INTEGER REFERENCES res_partner(id) DEFERRABLE INITIALLY DEFERRED,
    location_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    location_dest_id INTEGER NOT NULL REFERENCES stock_location(id) DEFERRABLE INITIALLY DEFERRED,
    date TEXT,
    state TEXT,
    write_date TEXT
);

CREATE TABLE stock_move_move_rel (
    move_orig_id INTEGER NOT NULL REFERENCES stock_move(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    move_dest_id INTEGER NOT NULL REFERENCES stock_move(id) ON DELETE CASCADE DEFERRABLE INITIALLY DEFERRED,
    PRIMARY KEY (move_orig_id, move_dest_id)
);

CREATE INDEX stock_move_picking_id_idx ON stock_move(picking_id);

CREATE INDEX stock_move_origin_returned_move_id_idx ON stock_move(origin_returned_move_id);

CREATE INDEX stock_move_sale_line_id_idx ON stock_move(sale_line_id);

CREATE INDEX stock_move_purchase_line_id_idx ON stock_move(purchase_line_id);

CREATE INDEX stock_move_line_move_id_idx ON stock_move_line(move_id);

CREATE INDEX stock_move_line_picking_id_idx ON stock_move_line(picking_id);

CREATE INDEX stock_move_line_lot_id_idx ON stock_move_line(lot_id);

CREATE INDEX stock_picking_return_id_idx ON stock_picking(return_id);

CREATE INDEX stock_picking_backorder_id_idx ON stock_picking(backorder_id);

CREATE INDEX stock_move_move_rel_move_dest_id_idx ON stock_move_move_rel(move_dest_id);

PRAGMA user_version = 3;
COMMIT;
