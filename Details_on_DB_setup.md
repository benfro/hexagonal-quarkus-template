# Details on DB setup

How the `migrator` / `app` / `readonly` roles and the `public` / `data` schemas fit together, and
exactly where each piece of that is configured. This is a deeper dive on top of the README's
"Database roles and schemas" section — read that first for the why; this is the where.

## The three roles, and what each can touch

Defined in `bootstrap/src/main/docker/init-db.sql`:

- **`migrator`** — DDL only. `nosuperuser nocreatedb nocreaterole`, but has `create` on the
  `order_service` database and on schema `public`. The only role allowed to create/alter tables
  and views.
- **`app`** — DML only (`select`/`insert`/`update`/`delete`). No `create` rights anywhere. Used
  for both reads and writes at runtime.
- **`readonly`** — `select` only, and only on schema `data`. Never granted anything on `public`.

## Why DML lands on `public` but reads of `data` go through `readonly`

This is enforced entirely by Postgres grants in `init-db.sql` — nothing in Quarkus/Hibernate/
Liquibase config decides this, they just connect as one role or another and inherit whatever that
role can do.

**`app` can do DML against `public`:**

```sql
grant usage on schema public to migrator, app;

alter default privileges for role migrator in schema public
    grant select, insert, update, delete on tables to app;
alter default privileges for role migrator in schema public
    grant usage, select on sequences to app;
```

`usage` lets `app` even see objects in `public`. The real permissions come from
`alter default privileges for role migrator in schema public ...` — a *standing policy*, not a
one-time grant: any table `migrator` creates in `public` from now on automatically grants `app`
these privileges the instant the table exists. Since Liquibase always runs as `migrator`
(`quarkus.liquibase.username=migrator`), every changeset's tables pick this up for free — no
`GRANT` statements needed in the changesets themselves.

**`readonly` is read-only, and scoped to `data`, not `public`:**

```sql
create schema data authorization migrator;
grant usage on schema data to app, readonly;

alter default privileges for role migrator in schema data
    grant select on tables to app, readonly;
```

Same mechanism, different schema: anything `migrator` creates in `data` (the views, via
`002-create-order-data-views.sql`) grants `select` to both `app` and `readonly`. `readonly` is
never given `usage` on `public` at all, so it structurally cannot see the base tables — only
whatever views get exposed through `data`.

## Where each role actually gets used at runtime

- `bootstrap/src/main/resources/application.properties`:
  `%local-db.quarkus.datasource.username=${DB_USERNAME:app}` — Hibernate/Panache connects as
  `app`. There is exactly **one** datasource configured for this app, no matter dev/test/
  local-db/prod.
  `quarkus.liquibase.username=${DB_MIGRATOR_USERNAME:migrator}` (defaulted per-profile) — Liquibase
  migrations connect as `migrator`, the only role with `create` on `public`/`order_service`.
- `readonly` is **never connected to by this application** — it isn't configured as a datasource
  anywhere in `application.properties`, and there's no code path that authenticates as it.

## Panache save vs. select — same role, same schema

A common point of confusion: Panache's `save`/`persist` and its `select`/`findById`/`list` queries
both run against the **same** role (`app`) and the **same** schema (`public`). There is no split
where writes go through `app` and reads go through `readonly` — both directions of traffic from
this application go through `app`.

`readonly` exists for a different, parallel consumer: external reporting/BI tools or other
services that want `select` access to the stable `data` views without ever touching the live
`public` tables directly. This app creates and grants that role (via `init-db.sql`) but never
authenticates as it itself — something else (a BI tool's own datasource, or a separate service)
would need its own connection configured with `readonly`'s credentials to actually use it.

## Summary table

| Role       | Rights                          | Schema(s)        | Connects as, in this app                     |
|------------|----------------------------------|-------------------|-----------------------------------------------|
| `migrator` | DDL (create/alter)              | `public`, `data`  | Liquibase, at startup only                    |
| `app`      | DML (select/insert/update/delete) | `public` (+ `select` on `data`) | Hibernate/Panache, for every query the app runs |
| `readonly` | `select` only                   | `data` only       | nobody in this app — external consumers only  |
