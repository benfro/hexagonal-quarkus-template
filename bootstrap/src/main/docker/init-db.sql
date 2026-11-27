-- One-time bootstrap, run by a Postgres superuser before Liquibase or the app ever connects
-- (e.g. mounted at /docker-entrypoint-initdb.d/init-db.sql for a local container; adapt for a
-- real environment, with real secrets, as a one-off DBA/ops step).
--
-- Creates the database and three roles:
--   migrator  - DDL only, used solely by Liquibase to run migrations
--   app       - DML only, used by the running application (Hibernate/Panache)
--   readonly  - SELECT only, scoped to the views schema, for reporting/BI/other
--               services -- it never sees the base tables in "public"
--
-- The ALTER DEFAULT PRIVILEGES statements are the key piece: they declare, once, what happens
-- to objects migrator creates in the future. From then on every Liquibase
-- changeset is free to create tables/views with zero GRANT statements of its own -- the right
-- role automatically gets the right access the moment the object exists.

create database order_service;

create role migrator with login password 'migrator' nosuperuser nocreatedb nocreaterole;
create role app       with login password 'app'       nosuperuser nocreatedb nocreaterole;
create role readonly  with login password 'readonly'  nosuperuser nocreatedb nocreaterole;

\connect order_service

grant connect, create on database order_service to migrator;
grant connect            on database order_service to app, readonly;

-- "public": the main schema. Tables live here, owned/evolved by the migrator role via Liquibase.
-- app can query it; readonly deliberately cannot -- it only ever
-- sees the views below.
grant create on schema public to migrator;
grant usage  on schema public to migrator, app;

-- "data": views only -- the stable, redactable read surface over "public".
create schema data authorization migrator;
grant usage on schema data to app, readonly;

alter default privileges for role migrator in schema public
    grant select, insert, update, delete on tables to app;
alter default privileges for role migrator in schema public
    grant usage, select on sequences to app;

alter default privileges for role migrator in schema data
    grant select on tables to app, readonly;
