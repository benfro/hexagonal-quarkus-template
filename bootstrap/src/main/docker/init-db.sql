-- One-time bootstrap, run by a Postgres superuser before Liquibase or the app ever connects
-- (e.g. mounted at /docker-entrypoint-initdb.d/init-db.sql for a local container; adapt for a
-- real environment, with real secrets, as a one-off DBA/ops step).
--
-- Creates the database and three roles:
--   order_service_migrator  - DDL only, used solely by Liquibase to run migrations
--   order_service_app       - DML only, used by the running application (Hibernate/Panache)
--   order_service_readonly  - SELECT only, scoped to the views schema, for reporting/BI/other
--                             services -- it never sees the base tables in "public"
--
-- The ALTER DEFAULT PRIVILEGES statements are the key piece: they declare, once, what happens
-- to objects order_service_migrator creates in the future. From then on every Liquibase
-- changeset is free to create tables/views with zero GRANT statements of its own -- the right
-- role automatically gets the right access the moment the object exists.

create database order_service;

create role order_service_migrator with login password 'migrator' nosuperuser nocreatedb nocreaterole;
create role order_service_app       with login password 'app'       nosuperuser nocreatedb nocreaterole;
create role order_service_readonly  with login password 'readonly'  nosuperuser nocreatedb nocreaterole;

\connect order_service

grant connect, create on database order_service to order_service_migrator;
grant connect            on database order_service to order_service_app, order_service_readonly;

-- "public": the main schema. Tables live here, owned/evolved by the migrator role via Liquibase.
-- order_service_app can query it; order_service_readonly deliberately cannot -- it only ever
-- sees the views below.
grant create on schema public to order_service_migrator;
grant usage  on schema public to order_service_migrator, order_service_app;

-- "order_service_data": views only -- the stable, redactable read surface over "public".
create schema order_service_data authorization order_service_migrator;
grant usage on schema order_service_data to order_service_app, order_service_readonly;

alter default privileges for role order_service_migrator in schema public
    grant select, insert, update, delete on tables to order_service_app;
alter default privileges for role order_service_migrator in schema public
    grant usage, select on sequences to order_service_app;

alter default privileges for role order_service_migrator in schema order_service_data
    grant select on tables to order_service_app, order_service_readonly;
