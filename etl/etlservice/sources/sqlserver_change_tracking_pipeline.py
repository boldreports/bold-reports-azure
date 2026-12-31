from typing import List

import dlt
import duckdb
import json
import sqlalchemy
import pandas as pd
from pathlib import Path
from dlt.sources.credentials import ConnectionStringCredentials
from dlt.common import pendulum

from sql_database import sql_database, sql_table

# Filled in by Bold DataHub (SourceConnectorHelper) before execution
pipeline_name = "__PIPELINE_NAME__"
credentials = "__CREDENTIALS__"
schema_name = "__SCHEMA_NAME__"
duckdb_filepath = "__DUCKDB_PATH__"
TABLES = __TABLES__
targetdb = "__TARGETDB__"
# Optional user query (from pipeline 'query' property). When set, the query is
# used for the full load and the I/U delta backfill (wrapped as a subselect and
# filtered to the changed primary keys). The single-table case applies the query
# to the one selected table; multi-table + query is not supported and is rejected
# during connector validation.
user_query = "__USER_QUERY__"

STATE_FILE = Path(__file__).resolve().parent / "change_tracking_state.json"


def load_state():
    """Read last_sync_version per table from the state file. Returns {} on first run."""
    if STATE_FILE.exists():
        with STATE_FILE.open("r", encoding="utf-8") as f:
            return json.load(f)
    return {}


def save_state(state):
    """Persist state atomically - write to a temp file then rename."""
    temp_file = STATE_FILE.with_suffix(".json.tmp")
    with temp_file.open("w", encoding="utf-8") as f:
        json.dump(state, f, indent=2)
    temp_file.replace(STATE_FILE)


def _quote_value(v):
    s = str(v)
    return "'" + s.replace("'", "''") + "'"


def _key_filter(primary_keys, pks):
    """Build an IN filter for the given PK tuples (values are quote-escaped)."""
    if len(primary_keys) == 1:
        key_list = ", ".join(_quote_value(pk[0]) for pk in pks)
        return f"[{primary_keys[0]}] IN ({key_list})"
    key_cols = ", ".join(f"[{k}]" for k in primary_keys)
    key_list = ", ".join(
        "(" + ", ".join(_quote_value(v) for v in pk) + ")" for pk in pks
    )
    return f"({key_cols}) IN ({key_list})"


def sync_table(pipeline, engine, table_name, primary_keys, state):
    quoted_table = f"[{schema_name}].[{table_name}]"

    # Capture the current version and the net changes since the last synced
    # version inside one snapshot, so the new version is consistent with the delta.
    with engine.connect() as conn:
        current_version = conn.exec_driver_sql(
            "SELECT CHANGE_TRACKING_CURRENT_VERSION()"
        ).scalar()
        min_valid_version = conn.exec_driver_sql(
            "SELECT CHANGE_TRACKING_MIN_VALID_VERSION(OBJECT_ID(" + _quote_value(f"{schema_name}.{table_name}") + "))"
        ).scalar()

        last_sync_version = state.get(table_name)

        change_rows = []
        if last_sync_version is not None:
            if int(min_valid_version) > int(last_sync_version):
                raise RuntimeError(
                    f"[CT] Change tracking retention expired for {schema_name}.{table_name}: "
                    f"last_sync_version={last_sync_version} < min_valid_version={min_valid_version}. "
                    f"A full refresh is required."
                )
            pk_select = ", ".join(f"c.[{k}]" for k in primary_keys)
            change_rows = conn.exec_driver_sql(
                f"SELECT {pk_select}, c.SYS_CHANGE_OPERATION "
                f"FROM CHANGETABLE(CHANGES {quoted_table}, {int(last_sync_version)}) AS c"
            ).fetchall()

    if last_sync_version is None:
        # First run: full load, then record the current version.
        # With a user query: load the query result (the query must return the
        # primary key columns). Without: load the whole source table.
        print(f"[CT] Initial full load for {table_name} at version {current_version}")
        if user_query:
            info = pipeline.run(
                pd.read_sql(user_query, engine),
                table_name=table_name,
                write_disposition="merge",
                primary_key=primary_keys
            )
            print(info)
        else:
            resource = sql_table(
                credentials=credentials,
                schema=schema_name,
                table=table_name,
                backend="pyarrow"
            )
            resource.apply_hints(primary_key=primary_keys, write_disposition="merge")
            info = pipeline.run(resource, table_name=table_name)
            print(info)
        state[table_name] = int(current_version)
        save_state(state)
        return

    if not change_rows:
        print(f"[CT] No changes for {table_name}")
        # Still advance the version so the state never falls behind the retention window
        state[table_name] = int(current_version)
        save_state(state)
        return

    # CHANGETABLE(CHANGES, version) returns net changes: one row per PK with
    # the latest operation (I/U/D) since the given version.
    operations = [row[-1].strip() for row in change_rows]
    pk_values = [tuple(row[:len(primary_keys)]) for row in change_rows]

    delete_pks = [pk for pk, op in zip(pk_values, operations) if op == "D"]
    iu_pks = [pk for pk, op in zip(pk_values, operations) if op in ("I", "U")]

    # I/U rows: fetch the latest committed rows and merge (upsert).
    # With a user query: the query becomes a subselect filtered to the changed
    # primary keys, so only the query's projection of the changed rows is merged.
    # The query MUST return the primary key columns for the merge to work.
    if iu_pks:
        BATCH_SIZE = 10000
        delta_frames = []
        fetched = 0
        total_batches = (len(iu_pks) + BATCH_SIZE - 1)
        for start in range(0, len(iu_pks), BATCH_SIZE):
            batch_pks = iu_pks[start:start + BATCH_SIZE]
            filter_sql = _key_filter(primary_keys, batch_pks)
            if user_query:
                delta_sql = f"SELECT * FROM ({user_query}) AS __ct_q WHERE {filter_sql}"
            else:
                delta_sql = f"SELECT * FROM {quoted_table} WHERE {filter_sql}"
            batch_df = pd.read_sql(delta_sql, engine)
            fetched += len(batch_df)
            print(
                f"[CT] {table_name}: batch {start // BATCH_SIZE + 1}/{total_batches} "
                f"fetched {len(batch_df)} rows"
            )
            delta_frames.append(batch_df)
        if fetched != len(iu_pks):
            raise RuntimeError(
                f"[CT] {table_name}: fetched {fetched} rows for {len(iu_pks)} "
                f"changed PKs - refusing to merge an incomplete delta"
            )
        delta_df = (
            pd.concat(delta_frames, ignore_index=True)
            if len(delta_frames) > 1
            else delta_frames[0]
        )
        info = pipeline.run(
            delta_df,
            write_disposition="merge",
            table_name=table_name,
            primary_key=primary_keys
        )
        print(info)

    # Record the deleted PKs in a pending-deletes queue inside staging so the
    # destination transform step (MSSQL destination) can propagate them into the
    # destination table after a successful load. dlt merge cannot delete, so the
    # queue is the source of truth for deletes; it is drained by the transform
    # step only after the destination load succeeds (failures replay next run).
    # The queue lives in a dedicated "__ct_meta" schema (NOT the dlt dataset
    # schema) so it is never picked up by the staging->destination load.
    if delete_pks:
        ddb = duckdb.connect(duckdb_filepath)
        try:
            ddb.execute('CREATE SCHEMA IF NOT EXISTS "__ct_meta"')
            ddb.execute(
                'CREATE TABLE IF NOT EXISTS "__ct_meta"."__ct_pending_deletes" '
                '(table_name VARCHAR, pk_columns VARCHAR, pk_values VARCHAR)'
            )
            pk_columns_json = json.dumps([k.lower() for k in primary_keys])
            for pk in delete_pks:
                pk_values_json = json.dumps([str(v) for v in pk])
                ddb.execute(
                    'INSERT INTO "__ct_meta"."__ct_pending_deletes" VALUES (?, ?, ?)',
                    [table_name, pk_columns_json, pk_values_json]
                )

            # Best-effort: also remove the deleted rows from DuckDB staging itself,
            # so stale rows are not merged back into the destination on later runs.
            # dlt may store the table under a differently-cased/snake-cased name,
            # so resolve the actual table name first and never fail the run here.
            actual = ddb.execute(
                "SELECT table_name FROM information_schema.tables "
                "WHERE table_schema = ? AND lower(table_name) = lower(?)",
                [pipeline_name, table_name.replace(" ", "_")]
            ).fetchone()
            if not actual:
                snake_actual = ddb.execute(
                    "SELECT table_name FROM information_schema.tables "
                    "WHERE table_schema = ? AND lower(replace(table_name, '_', '')) = ?",
                    [pipeline_name, table_name.replace(" ", "").lower()]
                ).fetchone()
                actual = snake_actual
            if actual:
                staging_table = actual[0]
                key_cols = ", ".join(f'"{k}"' for k in primary_keys)
                key_list = ", ".join(
                    "(" + ", ".join(_quote_value(v) for v in pk) + ")" for pk in delete_pks
                )
                try:
                    if len(primary_keys) == 1:
                        ddb.execute(
                            f'DELETE FROM "{pipeline_name}"."{staging_table}" '
                            f'WHERE "{primary_keys[0]}" IN ({key_list})'
                        )
                    else:
                        ddb.execute(
                            f'DELETE FROM "{pipeline_name}"."{staging_table}" '
                            f'WHERE ({key_cols}) IN ({key_list})'
                        )
                except Exception as ex:
                    print(f"[CT] Staging delete skipped for {table_name}: {ex}")
        finally:
            ddb.close()

    # The version is advanced only after extraction and load succeeded,
    # so a failed run replays the same delta (at-least-once; merge/delete are idempotent).
    state[table_name] = int(current_version)
    save_state(state)
    print(f"[CT] {table_name}: synced to version {current_version} ({len(iu_pks)} upserts, {len(delete_pks)} deletes)")


def run():
    pipeline = dlt.pipeline(
        pipeline_name=pipeline_name,
        destination=targetdb,
        dataset_name=pipeline_name
    )
    engine = sqlalchemy.create_engine(credentials)
    state = load_state()

    # Persist the per-table primary keys in a registry inside __ct_meta so the
    # destination transform steps can upsert by PK even when the pipeline yaml
    # does not carry primary_keys (then they would fall back to drop+insert,
    # which loses previously loaded rows on incremental runs).
    try:
        ddb = duckdb.connect(duckdb_filepath)
        try:
            ddb.execute('CREATE SCHEMA IF NOT EXISTS "__ct_meta"')
            ddb.execute(
                'CREATE TABLE IF NOT EXISTS "__ct_meta"."__ct_table_pks" '
                '(table_name VARCHAR, pk_columns VARCHAR)'
            )
            for table_name, primary_keys in TABLES.items():
                pk_columns_json = json.dumps([str(k).lower() for k in primary_keys])
                ddb.execute(
                    'DELETE FROM "__ct_meta"."__ct_table_pks" WHERE table_name = ?',
                    [table_name]
                )
                ddb.execute(
                    'INSERT INTO "__ct_meta"."__ct_table_pks" VALUES (?, ?)',
                    [table_name, pk_columns_json]
                )
        finally:
            ddb.close()
    except Exception as ex:
        print(f"[CT] PK registry write skipped: {ex}")

    for table_name, primary_keys in TABLES.items():
        sync_table(pipeline, engine, table_name, primary_keys, state)

    engine.dispose()


if __name__ == "__main__":
    run()