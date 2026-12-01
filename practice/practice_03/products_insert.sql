INSERT INTO products
	(sku, title, price, quantity, is_active,
	received_on, created_at, category_id)
VALUES
	('NB-001', 'Ноутбук', 60000.00, 5, TRUE, 
	'2026-11-09', '2026-11-09 10:00:00', 3),
	('MS-001', 'Мышь', 1500.00, 10, TRUE,
	'2026-11-09', '2026-11-09 10:00:00', 4);

SELECT product_id, sku, title, category_id
FROM products ORDER BY product_id;