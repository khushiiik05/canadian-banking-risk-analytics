"""Database connection helper.

Reads PostgreSQL connection settings from the project's .env file so that
credentials never appear in code or notebooks.

Usage:
    from src.db import get_engine
    engine = get_engine()
    df = pd.read_sql("SELECT 1", engine)
"""
import os
from pathlib import Path

from dotenv import load_dotenv
from sqlalchemy import create_engine
from sqlalchemy.engine import URL, Engine

PROJECT_ROOT = Path(__file__).resolve().parents[1]
load_dotenv(PROJECT_ROOT / ".env")


def get_engine() -> Engine:
    """Return a SQLAlchemy engine for the project database."""
    url = URL.create(
        drivername="postgresql+psycopg",
        username=os.environ["PGUSER"],
        password=os.environ["PGPASSWORD"],
        host=os.getenv("PGHOST", "localhost"),
        port=int(os.getenv("PGPORT", "5432")),
        database=os.environ["PGDATABASE"],
    )
    return create_engine(url)
