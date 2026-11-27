--liquibase formatted sql

--changeset order:002-create-order-data-views context:persistent-db
create view data.orders as
select id, customer_id, status, created_at
from orders;

create view data.order_lines as
select order_id, line_no, product_id, quantity, unit_price
from order_line;
