# كشف مطابقة متجري v7

المصدر هو مستودع Odoo الرسمي المنسوخ إلى حساب المشروع عند الالتزام b08abc76c8ba3bb31fa4490fd70220c455a9a92b. يعرض الكشف أسماء الأعمدة من ملف SQLite الفعلي. تجمع النماذج بين التخزين المباشر وعلاقات محفوظة بجداول وسيطة أو بمفاتيح في الطرف المقابل. المقارنة الساكنة تخص ملفات النماذج المفحوصة؛ تتحدد الحقول النهائية وصلاحية قراءتها من سجل النماذج على الخادم بعد تثبيته.

## الأعمدة حسب النموذج

### account.account

الأعمدة المحلية: account_type, active, code, currency_id, id, name, reconcile, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: account_type, code, reconcile

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: account_stock_expense_id, account_stock_variation_id, code_store, description, display_mapping_tab, non_trade, note, parent_id, parent_path

### account.account.tag

الأعمدة المحلية: active, applicability, country_id, id, name, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: color

### account.fiscal.position

الأعمدة المحلية: active, auto_apply, company_id, country_group_id, country_id, foreign_vat, id, name, sequence, vat_required, write_date, zip_from, zip_to

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: note

### account.fiscal.position.account

الأعمدة المحلية: account_dest_id, account_src_id, id, position_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### account.full.reconcile

الأعمدة المحلية: id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### account.journal

الأعمدة المحلية: active, code, company_id, currency_id, id, name, type, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: code

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: alias_name, bank_account_id, bank_statements_source, default_account_id, incoming_einvoice_notification_email, invoice_reference_model, invoice_reference_type, invoice_template_pdf_report_id, is_self_billing, journal_group_id, loss_account_id, non_deductible_account_id, profit_account_id, restrict_mode_hash_table, sequence, sequence_override_regex

### account.move

الأعمدة المحلية: amount_residual, amount_tax, amount_total, amount_untaxed, commercial_partner_id, company_id, currency_id, date, fiscal_position_id, id, invoice_currency_rate, invoice_date, invoice_date_due, invoice_origin, invoice_payment_term_id, journal_id, move_type, name, origin_payment_id, partner_id, payment_reference, payment_state, ref, reversed_entry_id, state, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: amount_residual, amount_tax, amount_total, amount_untaxed, commercial_partner_id, company_id, currency_id, date, fiscal_position_id, invoice_currency_rate, invoice_date_due, invoice_payment_term_id, journal_id, name, payment_reference, payment_state

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: auto_post, auto_post_origin_id, import_source_attachment_id, inalterable_hash, inventory_closing, invoice_pdf_report_file, invoice_source_email, invoice_vendor_bill_id, is_manually_modified, is_move_sent, made_sequence_gap, posted_before, purchase_id, purchase_vendor_bill_id, quick_edit_total_amount, review_state, secure_sequence_number, sending_data, show_name_warning, show_update_fpos, statement_line_id, tax_cash_basis_origin_move_id, tax_cash_basis_rec_id

### account.move.line

الأعمدة المحلية: account_id, amount_currency, amount_residual, amount_residual_currency, balance, credit, currency_id, date_maturity, debit, discount, display_type, full_reconcile_id, id, move_id, name, parent_id, partner_id, price_subtotal, price_total, price_unit, product_id, product_uom_id, purchase_line_id, quantity, reconciled, sequence, tax_line_id, tax_repartition_line_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: account_id, amount_currency, amount_residual, amount_residual_currency, balance, credit, currency_id, debit, display_type, name, parent_id, partner_id, price_subtotal, price_total, price_unit, product_uom_id, quantity, reconciled, sequence, tax_line_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: analytic_distribution, cogs_origin_id, collapse_composition, collapse_prices, deductible_percentage, discount_amount_currency, discount_balance, discount_date, extra_tax_data, group_tax_id, is_downpayment, is_imported, matching_number, open_on, reconcile_model_id, search_account_id, tax_base_amount

### account.partial.reconcile

الأعمدة المحلية: amount, company_currency_id, company_id, credit_amount_currency, credit_currency_id, credit_move_id, debit_amount_currency, debit_currency_id, debit_move_id, exchange_move_id, full_reconcile_id, id, max_date, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: company_currency_id, company_id, credit_currency_id, debit_currency_id, max_date

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: draft_caba_move_vals

### account.payment

الأعمدة المحلية: amount, amount_company_currency_signed, amount_signed, company_id, currency_id, date, destination_account_id, id, is_matched, is_reconciled, journal_id, memo, move_id, name, outstanding_account_id, partner_id, partner_type, payment_method_id, payment_method_line_id, payment_reference, payment_type, state, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: amount_company_currency_signed, amount_signed, company_id, currency_id, destination_account_id, is_matched, is_reconciled, journal_id, name, outstanding_account_id, payment_method_id, payment_method_line_id, state

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: is_sent, paired_internal_transfer_payment_id

### account.payment.method

الأعمدة المحلية: code, id, name, payment_type, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### account.payment.method.line

الأعمدة المحلية: id, journal_id, name, payment_account_id, payment_method_id, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: name

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### account.payment.term

الأعمدة المحلية: active, company_id, discount_days, discount_percentage, early_discount, early_pay_discount_computation, id, name, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: early_pay_discount_computation

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: display_on_invoice, example_amount, example_date, note

### account.payment.term.line

الأعمدة المحلية: days_next_month, delay_type, id, nb_days, payment_id, value, value_amount, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: nb_days, value_amount

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### account.tax

الأعمدة المحلية: active, amount, amount_type, company_id, country_id, id, include_base_amount, invoice_label, is_base_affected, name, price_include, price_include_override, sequence, tax_group_id, type_tax_use, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: country_id, price_include, tax_group_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: analytic, cash_basis_transition_account_id, description, invoice_legal_notes, tax_exigibility, tax_scope

### account.tax.group

الأعمدة المحلية: company_id, country_id, id, name, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: country_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: pos_receipt_label, preceding_subtotal

### account.tax.repartition.line

الأعمدة المحلية: account_id, document_type, factor_percent, id, repartition_type, sequence, tax_id, use_in_tax_closing, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: use_in_tax_closing

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### product.attribute

الأعمدة المحلية: active, create_variant, display_type, id, name, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### product.attribute.value

الأعمدة المحلية: active, attribute_id, default_extra_price, html_color, id, is_custom, name, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: color, image

### product.category

الأعمدة المحلية: company_id, id, name, parent_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: filter_for_stock_putaway_rule, packaging_reserve_method, parent_path, product_properties_definition, property_account_expense_categ_id, property_account_income_categ_id, property_cost_method, property_price_difference_account_id, property_stock_journal, property_stock_valuation_account_id, property_valuation, removal_strategy_id

### product.pricelist

الأعمدة المحلية: active, company_id, currency_id, id, name, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: sequence

### product.pricelist.item

الأعمدة المحلية: applied_on, base, base_pricelist_id, categ_id, compute_price, date_end, date_start, fixed_price, id, min_quantity, price_discount, price_markup, price_max_margin, price_min_margin, price_round, price_surcharge, pricelist_id, product_id, product_tmpl_id, uom_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: applied_on, price_markup

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### product.product

الأعمدة المحلية: active, barcode, default_code, id, product_tmpl_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: write_date

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: base_unit_count, base_unit_id, catalog_is_in_order, catalog_is_in_selected_section, image_variant_1920, lot_properties_definition, qty_available, standard_price, volume, weight

### product.supplierinfo

الأعمدة المحلية: company_id, currency_id, date_end, date_start, delay, discount, id, min_qty, partner_id, price, price_discounted, product_code, product_id, product_name, product_tmpl_id, sequence, uom_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: price_discounted, product_id, product_tmpl_id, uom_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### product.template

الأعمدة المحلية: active, categ_id, company_id, currency_id, id, is_storable, list_price, name, purchase_ok, sale_ok, tracking, type, uom_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: currency_id, is_storable, purchase_ok, tracking

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: color, description, description_picking, description_pickingin, description_pickingout, description_purchase, description_sale, is_favorite, location_id, lot_sequence_id, product_properties, property_account_expense_id, property_account_income_id, property_stock_inventory, property_stock_production, responsible_id, sequence, warehouse_id

### product.template.attribute.line

الأعمدة المحلية: active, attribute_id, id, product_tmpl_id, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### product.template.attribute.value

الأعمدة المحلية: attribute_line_id, id, price_extra, product_attribute_value_id, ptav_active, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: color, show_price_extra

### product.uom

الأعمدة المحلية: barcode, company_id, id, product_id, uom_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### purchase.order

الأعمدة المحلية: amount_tax, amount_total, amount_untaxed, company_id, currency_id, currency_rate, date_approve, date_order, date_planned, fiscal_position_id, id, invoice_status, locked, name, origin, partner_id, partner_ref, payment_term_id, state, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: amount_tax, amount_total, amount_untaxed, currency_id, currency_rate, date_planned, invoice_status

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: acknowledged, dest_address_id, is_late, note, priority, user_id

### purchase.order.line

الأعمدة المحلية: date_planned, discount, display_type, id, is_downpayment, name, order_id, parent_id, price_subtotal, price_tax, price_total, price_unit, product_id, product_qty, product_uom_qty, qty_invoiced, qty_received, qty_to_invoice, sequence, uom_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: date_planned, discount, name, parent_id, price_subtotal, price_tax, price_total, price_unit, product_uom_qty, qty_invoiced, qty_received, qty_to_invoice

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: bill_to_receive, prepaid_expense, qty_received_manual

### res.company

الأعمدة المحلية: active, currency_id, id, name, parent_id, partner_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: name

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: external_report_layout_id, font, paperformat_id, parent_path, primary_color, report_footer, report_header, report_tables_id, secondary_color, sequence

### res.country

الأعمدة المحلية: code, currency_id, id, name, phone_code, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: address_format, address_view_id, name_position, state_required, vat_label, zip_applicability

### res.country.group

الأعمدة المحلية: code, id, name, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### res.country.state

الأعمدة المحلية: code, country_id, id, name, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### res.currency

الأعمدة المحلية: active, decimal_places, id, name, rounding, symbol, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: decimal_places

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: currency_subunit_label, currency_unit_label, full_name, iso_numeric, position

### res.currency.rate

الأعمدة المحلية: company_id, company_rate, currency_id, id, inverse_company_rate, name, rate, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: company_rate, inverse_company_rate

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### res.partner

الأعمدة المحلية: active, city, commercial_partner_id, company_id, country_id, customer_rank, email, id, name, parent_id, phone, property_account_position_id, property_payment_term_id, property_supplier_payment_term_id, ref, state_id, street, street2, supplier_rank, vat, write_date, zip

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: commercial_partner_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: additional_identifiers, autopost_bills, barcode, color, comment, credit_limit, display_invoice_edi_format, employee, function, ignore_abnormal_invoice_amount, ignore_abnormal_invoice_date, industry_id, invoice_edi_format_store, invoice_sending_method, invoice_template_pdf_report_id, partner_latitude, partner_longitude, property_account_payable_id, property_account_receivable_id, property_inbound_payment_method_line_id, property_outbound_payment_method_line_id, qr_code_method, trust, type, tz, website

### sale.order

الأعمدة المحلية: amount_tax, amount_total, amount_untaxed, client_order_ref, company_id, currency_id, currency_rate, date_order, fiscal_position_id, id, invoice_status, locked, name, origin, partner_id, partner_invoice_id, partner_shipping_id, payment_term_id, pricelist_id, state, validity_date, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: amount_tax, amount_total, amount_untaxed, currency_id, currency_rate, fiscal_position_id, invoice_status, partner_invoice_id, partner_shipping_id, payment_term_id, pricelist_id, validity_date

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: analytic_account_id, campaign_id, commitment_date, create_date, invoice_overages, invoicing_closed, is_unfulfilled, medium_id, pending_email_template_id, reference, signature, signed_by, signed_on, source_id

### sale.order.line

الأعمدة المحلية: discount, display_type, id, is_downpayment, name, order_id, parent_id, price_subtotal, price_tax, price_total, price_unit, product_id, product_uom_id, product_uom_qty, qty_delivered, qty_invoiced, qty_to_invoice, section_qty, section_uom_id, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: discount, name, parent_id, price_subtotal, price_tax, price_total, price_unit, product_uom_id, product_uom_qty, qty_delivered, qty_invoiced, qty_to_invoice, section_qty, section_uom_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: collapse_composition, collapse_prices, combo_item_id, deferred_revenue, extra_tax_data, invoice_to_be_issued, is_expense, linked_line_id, linked_virtual_id, selected_combo_items, technical_price_unit, virtual_id

### stock.location

الأعمدة المحلية: active, barcode, company_id, complete_name, id, location_id, name, usage, warehouse_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: complete_name, warehouse_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: cyclic_inventory_frequency, last_inventory_date, parent_path, removal_strategy_id, storage_category_id

### stock.lot

الأعمدة المحلية: company_id, id, name, product_id, ref, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: company_id, name

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: lot_properties, note

### stock.move

الأعمدة المحلية: company_id, date, id, is_inventory, is_scrap, location_dest_id, location_id, origin_returned_move_id, picked, picking_id, picking_type_id, product_id, product_uom_qty, purchase_line_id, quantity, quantity_product_uom, sale_line_id, state, uom_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: location_dest_id, location_id, picked, picking_type_id, quantity, quantity_product_uom, uom_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: additional, date_deadline, description_picking_manual, forecasted_location_id, inventory_name, next_serial, next_serial_count, orderpoint_id, origin, price_unit, procure_method, procurement_values, propagate_cancel, restrict_partner_id, rule_id, sequence, should_replenish_scrapped, warehouse_id

### stock.move.line

الأعمدة المحلية: company_id, date, id, location_dest_id, location_id, lot_id, lot_name, move_id, owner_id, package_id, picked, picking_id, product_id, quantity, quantity_product_uom, result_package_id, state, uom_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: date, location_dest_id, location_id, picked, quantity, quantity_product_uom, state, uom_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: is_entire_pack, package_history_id, quant_id

### stock.package

الأعمدة المحلية: company_id, id, location_id, name, owner_id, parent_package_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: company_id, location_id, owner_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: pack_date, package_dest_id, package_type_id, parent_path, shipping_weight

### stock.picking

الأعمدة المحلية: backorder_id, company_id, date_done, id, location_dest_id, location_id, name, origin, partner_id, picking_type_id, return_id, scheduled_date, state, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: company_id, location_dest_id, location_id, scheduled_date, state

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: batch_id, batch_sequence, is_locked, note, owner_id, picking_properties, printed, priority, return_reason_id, search_date_category, show_return, signature, user_id

### stock.picking.type

الأعمدة المحلية: active, code, company_id, default_location_dest_id, default_location_src_id, id, name, return_picking_type_id, warehouse_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: default_location_dest_id, default_location_src_id, warehouse_id

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: allocated_location_id, auto_batch, auto_print_delivery_slip, auto_print_lot_labels, auto_print_package_label, auto_print_packages, auto_print_product_labels, auto_print_reception_report, auto_print_reception_report_labels, auto_print_return_slip, auto_show_allocation_report, barcode, batch_auto_confirm, batch_group_by_dest_loc, batch_group_by_destination, batch_group_by_partner, batch_group_by_src_loc, batch_max_lines, batch_max_pickings, batch_properties_definition, color, create_backorder, lot_label_format, move_type, package_label_to_print, picking_properties_definition, product_label_format, reservation_days_before, reservation_days_before_priority, reservation_method, sequence, sequence_id, set_package_type, show_entire_packs, wave_date_granularity, wave_group_by_category, wave_group_by_date, wave_group_by_location, wave_group_by_product

### stock.quant

الأعمدة المحلية: company_id, fetched_at, id, in_date, inventory_date, inventory_diff_quantity, inventory_quantity, inventory_quantity_set, is_outdated, last_count_date, location_id, lot_id, owner_id, package_id, product_id, quantity, reserved_quantity, user_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: company_id, inventory_date, inventory_diff_quantity, inventory_quantity_set, is_outdated, last_count_date

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: on_hand

### stock.scrap.reason.tag

الأعمدة المحلية: color, id, name, sequence, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: —

### stock.warehouse

الأعمدة المحلية: active, code, company_id, id, lot_stock_id, name, view_location_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: —

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: delivery_route_id, delivery_steps, in_type_id, int_type_id, mto_pull_id, out_type_id, pack_type_id, partner_id, pick_type_id, qc_type_id, reception_route_id, reception_steps, sequence, store_type_id, wh_input_stock_loc_id, wh_output_stock_loc_id, wh_pack_stock_loc_id, wh_qc_stock_loc_id, xdock_type_id

### uom.uom

الأعمدة المحلية: active, factor, id, name, relative_factor, relative_uom_id, write_date

الأعمدة المحلية ذات تعريف محسوب أو مرتبط في الملفات المفحوصة: factor

حقول مباشرة إضافية في المصدر تستحق المراجعة حسب وظيفة التطبيق: package_type_id, parent_path

## الجداول المحلية وجداول العلاقات

account_account_res_company_rel، account_account_tag_account_move_line_rel، account_account_tag_account_tax_repartition_line_rel، account_fiscal_position_account_tax_rel، account_fiscal_position_res_country_state_rel، account_move__account_payment، account_move_line_account_tax_rel، account_tax_alternatives، account_tax_filiation_rel، account_tax_purchase_order_line_rel، account_tax_sale_order_line_rel، cache_scope، outbox، product_attribute_value_product_template_attribute_line_rel، product_company_cost، product_supplier_taxes_rel، product_taxes_rel، product_template_attribute_excluded_value_ids_rel، product_template_uom، product_variant_combination، res_country_res_country_group_rel، sale_order_line_invoice_rel، stock_move_move_rel، stock_move_stock_scrap_reason_tag_rel، sync_cursor
