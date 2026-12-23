from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool


def create_pool(database_url, max_size):
    return ConnectionPool(
        database_url,
        min_size=1,
        max_size=max_size,
        timeout=10,
        kwargs={"row_factory": dict_row, "connect_timeout": 3},
        check=ConnectionPool.check_connection,
        open=True,
    )
