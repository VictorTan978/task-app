# TiDB migrations

Used **only** when `SPRING_FLYWAY_LOCATIONS=classpath:db/migration-tidb` is set (production on Render with TiDB Cloud).
Local development, CI and tests use `db/migration` (MySQL 8.4) and never read this folder.

## Why it exists

TiDB (new collation framework on) rejects some statements in `db/migration`, so Flyway fails there:

- V3 uses `utf8mb4_0900_as_ci` (error 1273). V4 reverts the column to `utf8mb4_0900_ai_ci`, so skipping V3 changes nothing.
- V10 creates a unique expression index on `IF(personal, owner_id, NULL)`; TiDB does not allow `IF` in expression indexes.

Applied migrations must never be edited, so instead of patching `db/migration` this folder holds a TiDB-adapted
**baseline**: `V15__tidb_full_schema.sql` creates the schema that V1..V15 produce on MySQL, in one file.

## Rule for every new migration

When you add `V16__x.sql` (or later) to `db/migration`, add a TiDB-compatible `V16__x.sql` **with the same version
number** here. Test it against TiDB (`docker run -d -p 4001:4000 pingcap/tidb:v8.5.1`) before deploying.

## Known differences from MySQL

- V3 skipped (see above).
- `lists.personal_owner_id`: a VIRTUAL generated column `IF(personal, owner_id, NULL)` with a UNIQUE key replaces the
  expression index. Same effect (one personal list per owner). The JPA entity does not map it; `ddl-auto: validate` ignores extra columns.
- CHECK constraints are written in the DDL, but TiDB ignores them (and does not store them) unless the global variable
  `tidb_enable_check_constraint` is ON when the table is created. Do not rely on them; the app validates input itself.
- `DESC` index parts are accepted but stored ascending (TiDB can still scan the index backwards).
- Version history table `flyway_schema_history` is created by Flyway; the first row is V15 "tidb full schema".
- Isolation: run the app at READ COMMITTED on TiDB (`SPRING_DATASOURCE_HIKARI_TRANSACTION_ISOLATION=TRANSACTION_READ_COMMITTED`,
  see `backend/README.md`), otherwise plain reads after a `FOR UPDATE` see a stale snapshot and concurrent limits/tag writes break.
- Switching an existing database between the two folders is not possible: pick one per database.
