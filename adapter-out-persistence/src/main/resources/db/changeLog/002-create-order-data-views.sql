--liquibase formatted sql

--changeset order-service:002-create-order-data-views context:persistent-db
create view order_service_data.orders as
select id, customer_id, status, created_at
from orders;

create view order_service_data.order_lines as
select order_id, line_no, product_id, quantity, unit_price
from order_line;
